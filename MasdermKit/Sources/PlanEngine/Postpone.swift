import DeviceKnowledge

/// Posponer una sesión a otra noche porque la usuaria quiere.
public extension PlanEngine {
    /// Mueve la sesión completa del día `day` a la noche `target`. Devuelve nil si esa noche no se puede.
    ///
    /// Lo que hubiera esa noche deja su sitio (1 sesión al día) y la noche siguiente queda solo con COOL
    /// (noches alternas). Las sesiones completas de esas dos noches se corren a los siguientes huecos,
    /// igual que al saltarse una noche, así se mantienen los días de tratamiento elegidos.
    static func postpone(_ day: LocalDay, to target: LocalDay, in plan: Plan,
                         eligibility: Eligibility = .init()) -> Plan? {
        guard target > day, target <= plan.end, eligibility.blocks(target) == nil,
              let i = plan.sessions.firstIndex(where: { $0.day == day && $0.status == .planned }),
              plan.sessions[i].recipe.isFullSession else { return nil }
        var result = plan
        var moved = plan.sessions[i]
        result.sessions[i].status = .skipped
        moved.day = target

        var displaced = plan.sessions.filter { $0.day == target }
        result.sessions.removeAll { $0.day == target }
        result.sessions.append(moved)
        if let j = result.sessions.firstIndex(where: {
            $0.day == target.adding(days: 1) && $0.status == .planned && $0.recipe.isFullSession
        }) {
            displaced.append(result.sessions[j])
            result.sessions[j].recipe = .coolOnly
        }
        result.sessions.sort { $0.day < $1.day }
        for s in displaced where s.status == .planned && s.recipe.isFullSession {
            result = shift(s, in: result, eligibility: eligibility)
        }
        return RuleValidator.validate(schedule: result.sessions).isEmpty ? result : nil
    }

    /// Noches a las que se puede mover la sesión del día `day` sin romper el descanso.
    static func postponeNights(for day: LocalDay, in plan: Plan, eligibility: Eligibility = .init(),
                               within days: Int = 28) -> [LocalDay] {
        guard days > 0 else { return [] }
        return (1...days).map { day.adding(days: $0) }
            .filter { postpone(day, to: $0, in: plan, eligibility: eligibility) != nil }
    }

    /// Noche en la que se haría la sesión del día `day` si se salta con `skip`. nil si ya no cabe en el plan.
    static func nextNight(afterSkipping day: LocalDay, in plan: Plan, eligibility: Eligibility = .init()) -> LocalDay? {
        skip(day, in: plan, eligibility: eligibility).sessions
            .first { $0.day > day && $0.status == .planned && $0.recipe.isFullSession }?.day
    }
}

/// Lo necesario para deshacer la última vez que se pospuso una sesión.
public struct PostponeUndo: Codable, Hashable, Sendable {
    /// Día que tenía la sesión.
    public var day: LocalDay
    /// Noche a la que se ha movido.
    public var target: LocalDay
    public var before: Plan
    public var after: Plan
    /// Noche en que se pospuso.
    public var madeOn: LocalDay

    public init(day: LocalDay, target: LocalDay, before: Plan, after: Plan, madeOn: LocalDay) {
        self.day = day
        self.target = target
        self.before = before
        self.after = after
        self.madeOn = madeOn
    }

    /// El plan de antes, solo si es la misma noche y no se ha cambiado nada más desde entonces.
    public func restored(from current: Plan, tonight: LocalDay) -> Plan? {
        tonight == madeOn && current == after ? before : nil
    }

    /// Al correr las demás, la última ya no cabe antes del final del plan.
    public var losesSession: Bool { Self.pending(after) < Self.pending(before) }

    private static func pending(_ plan: Plan) -> Int {
        plan.sessions.filter { $0.status == .planned && $0.recipe.isFullSession }.count
    }
}

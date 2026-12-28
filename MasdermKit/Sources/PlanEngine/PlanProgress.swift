/// Cuánto se ha avanzado en un plan contando todas las veces que se ha empezado.
/// Es lo que llena su anillo: cuentan las sesiones hechas, no los días que pasan.
public struct PlanProgress: Hashable, Sendable, Identifiable {
    public enum Status: Sendable { case notStarted, active, paused, completed }

    public var templateID: PlanTemplateID
    public var done: Int
    public var target: Int
    /// Noches de solo COOL hechas con un plan de tratamiento. No llenan el anillo, pero se enseñan aparte.
    public var coolNights: Int
    /// Es el plan que se está siguiendo ahora.
    public var isCurrent: Bool

    public var id: PlanTemplateID { templateID }
    public var fraction: Double { min(1, Double(done) / Double(max(target, 1))) }

    public var status: Status {
        if done >= target { return .completed }
        if isCurrent { return .active }
        return done > 0 ? .paused : .notStarted
    }

    /// - Parameter plans: todos los planes empezados, el actual primero.
    public init(of id: PlanTemplateID, in plans: [Plan]) {
        let template = PlanTemplate.template(id)
        let counts = plans.filter { $0.templateID == id }.map { plan in
            plan.sessions.filter { $0.status == .done && ($0.recipe.isFullSession || id == .coolOnly) }.count
        }
        templateID = id
        coolNights = id == .coolOnly ? 0 : plans.filter { $0.templateID == id }.reduce(0) { total, plan in
            total + plan.sessions.filter { $0.status == .done && !$0.recipe.isFullSession }.count
        }
        target = template.targetSessions
        isCurrent = plans.first?.templateID == id
        // Iniciación va en orden (semana 1, semana 2): al repetirla se empieza de cero.
        done = template.canContinue ? counts.reduce(0, +) : counts.max() ?? 0
    }

    /// Semanas que faltan al volver a un plan a medias. nil si toca empezarlo entero.
    public var remainingWeeks: Int? {
        let template = PlanTemplate.template(templateID)
        guard template.canContinue, done > 0, done < target else { return nil }
        return (target - done + template.sessionsPerWeek - 1) / template.sessionsPerWeek
    }
}

public extension PlanTemplate {
    /// Sesiones que cuentan cada semana: 3 de tratamiento o, en Solo COOL, una al día.
    var sessionsPerWeek: Int { id == .coolOnly ? 7 : SessionWeekdays.standard.count }
    /// Sesiones para completar el plan (36 en los de 12 semanas).
    var targetSessions: Int { defaultWeeks * sessionsPerWeek }
    /// Se puede dejar y seguir más adelante: todas sus semanas son equivalentes.
    var canContinue: Bool { weeklyRoutine.count <= 1 }
}

public extension PlanEngine {
    /// Alarga un plan empezado cuando los planes duraban menos. Lo que ya tenía no cambia:
    /// solo se añaden, desde `today`, las semanas que faltan hasta la duración actual.
    static func extendToFullLength(_ plan: Plan, weekdays: Set<Int>? = nil, from today: LocalDay,
                                   eligibility: Eligibility = .init()) -> Plan {
        let level = plan.sessions.lazy.flatMap(\.recipe.blocks).compactMap(\.level).first ?? 1
        let fresh = generate(PlanRequest(template: plan.templateID, start: plan.start, weekdays: weekdays,
                                         level: level, eligibility: eligibility))
        guard fresh.end > plan.end else { return plan }
        var result = plan
        for var s in fresh.sessions where s.day > plan.end && s.day >= today {
            if !RuleValidator.canSchedule(s.recipe, on: s.day, existing: result.sessions).isEmpty {
                s.recipe = .coolOnly
            }
            result.sessions.append(s)
        }
        result.end = fresh.end
        return result
    }
}

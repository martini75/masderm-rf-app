import DeviceKnowledge

/// Situación de la usuaria que puede bloquear el uso del aparato.
public struct Eligibility: Codable, Sendable, Hashable {
    public var contraindications: Set<Contraindication>
    /// Fecha de la última intervención estética (bótox, hilos tensores…).
    public var lastAestheticProcedure: LocalDay?

    public init(contraindications: Set<Contraindication> = [], lastAestheticProcedure: LocalDay? = nil) {
        self.contraindications = contraindications
        self.lastAestheticProcedure = lastAestheticProcedure
    }

    public var blockedByContraindication: Bool { !contraindications.isEmpty }

    /// Primer día en que se puede volver a usar tras una intervención estética.
    public var aestheticBlockEnds: LocalDay? {
        lastAestheticProcedure?.adding(months: SafetyLimits.monthsToWaitAfterAestheticProcedure)
    }

    public func blocks(_ day: LocalDay) -> RuleViolation? {
        if blockedByContraindication { return .blockedByContraindication }
        if let end = aestheticBlockEnds, day < end { return .blockedAfterAestheticProcedure(until: end) }
        return nil
    }
}

public struct PlanRequest: Sendable {
    public var template: PlanTemplateID
    public var start: LocalDay
    public var weeks: Int?
    public var weekdays: Set<Int>?
    public var level: Int
    public var eligibility: Eligibility
    public var officialCalendar: OfficialCalendar

    public init(template: PlanTemplateID, start: LocalDay, weeks: Int? = nil, weekdays: Set<Int>? = nil,
                level: Int = 1, eligibility: Eligibility = .init(), officialCalendar: OfficialCalendar = .manual) {
        self.template = template
        self.start = start
        self.weeks = weeks
        self.weekdays = weekdays
        self.level = level
        self.eligibility = eligibility
        self.officialCalendar = officialCalendar
    }
}

/// Motor de reglas: genera planes que nunca superan los límites del manual.
public enum PlanEngine {

    public static func generate(_ request: PlanRequest) -> Plan {
        let template = PlanTemplate.template(request.template)
        let weeks = max(1, request.weeks ?? template.defaultWeeks)
        // Una rutina de varias semanas distintas (Iniciación) empieza siempre en lunes:
        // hasta entonces solo COOL, y el plan dura sus semanas completas desde ese lunes.
        let routineStart: LocalDay = {
            guard template.weeklyRoutine.count > 1, request.start.isoWeekday != 1 else { return request.start }
            return request.start.adding(days: 8 - request.start.isoWeekday)
        }()
        let end = routineStart.adding(days: weeks * 7 - 1)
        let level = min(max(template.fixedLevel ?? request.level, DeviceSpec.levels.lowerBound), DeviceSpec.levels.upperBound)
        var isDraft = false

        if request.eligibility.blockedByContraindication {
            // Sin sesiones con el aparato: solo tutorial.
            return Plan(templateID: template.id, start: request.start, end: end, sessions: [], isDraft: false)
        }

        var sessions: [ScheduledSession] = []

        func place(_ recipe: SessionRecipe, on day: LocalDay, draft: Bool) -> Bool {
            if request.eligibility.blocks(day) != nil { return false }
            guard RuleValidator.canSchedule(recipe, on: day, existing: sessions).isEmpty else { return false }
            sessions.removeAll { $0.day == day }
            sessions.append(ScheduledSession(day: day, recipe: recipe, isDraft: draft))
            return true
        }

        if template.id == .official {
            let cal = request.officialCalendar
            isDraft = cal.isDraft
            // El calendario del manual empieza en lunes.
            let monday = request.start.adding(days: -(request.start.isoWeekday - 1))
            var day = request.start
            while day <= end {
                let index = monday.days(to: day) % cal.pattern.count
                if let recipe = cal.recipe(for: cal.entry(at: index, sessionDays: request.weekdays), level: level) {
                    if !place(recipe, on: day, draft: cal.isDraft), recipe.isFullSession {
                        _ = place(.coolOnly, on: day, draft: cal.isDraft)
                    }
                }
                day = day.adding(days: 1)
            }
        } else if !template.weeklyRoutine.isEmpty {
            // Rutina fija por día de la semana. Si la usuaria ha elegido otros días de tratamiento
            // (por ejemplo martes, jueves y sábado), las sesiones pasan a esos días en el mismo orden.
            let monday = routineStart.adding(days: -(routineStart.isoWeekday - 1))
            var day = request.start
            while day <= end {
                let entry: PlanDay = day < routineStart
                    ? .cool
                    : template.routineDay(week: monday.days(to: day) / 7, weekday: day.isoWeekday,
                                          sessionDays: request.weekdays) ?? .rest
                switch entry {
                case .session(let recipe):
                    if !place(recipe.withLevel(level), on: day, draft: false), template.coolOnOtherDays {
                        _ = place(.coolOnly, on: day, draft: false)
                    }
                case .cool:
                    _ = place(.coolOnly, on: day, draft: false)
                case .rest:
                    break
                }
                day = day.adding(days: 1)
            }
        } else {
            let weekdays = request.weekdays ?? template.defaultWeekdays
            var rotationIndex = 0
            var day = request.start
            while day <= end {
                var placed = false
                if !template.rotation.isEmpty, weekdays.contains(day.isoWeekday) {
                    let recipe = template.rotation[rotationIndex % template.rotation.count].withLevel(level)
                    placed = place(recipe, on: day, draft: false)
                    if placed { rotationIndex += 1 }
                }
                if !placed, template.coolOnOtherDays {
                    _ = place(.coolOnly, on: day, draft: false)
                }
                day = day.adding(days: 1)
            }
        }

        sessions.sort { $0.day < $1.day }
        assert(RuleValidator.validate(schedule: sessions).isEmpty, "El motor generó un plan que rompe el manual")
        return Plan(templateID: template.id, start: request.start, end: end, sessions: sessions, isDraft: isDraft)
    }

    /// La usuaria cambia sus días de tratamiento con el plan ya empezado. Lo ya hecho
    /// se queda como está; desde `today` el plan se rehace con los días nuevos, sin mover el
    /// inicio ni el final. Si la primera sesión nueva caería justo después de una ya hecha,
    /// ese día pasa a COOL para respetar las noches alternas.
    public static func changeWeekdays(_ weekdays: Set<Int>, in plan: Plan, from today: LocalDay,
                                      eligibility: Eligibility = .init()) -> Plan {
        let level = plan.sessions.lazy.flatMap(\.recipe.blocks).compactMap(\.level).first ?? 1
        // Una semana de margen: Iniciación puede empezar el lunes siguiente. Lo que pase del final se descarta.
        let weeks = (plan.start.days(to: plan.end) + 1 + 6) / 7 + 1
        let fresh = generate(PlanRequest(template: plan.templateID, start: plan.start, weeks: weeks,
                                         weekdays: weekdays, level: level, eligibility: eligibility))
        // La de esta noche también se conserva si ya está hecha.
        var sessions = plan.sessions.filter { $0.day < today || ($0.day == today && $0.status == .done) }
        let firstNew = sessions.last?.day == today ? today.adding(days: 1) : today
        for var s in fresh.sessions where s.day >= firstNew && s.day <= plan.end {
            if !RuleValidator.canSchedule(s.recipe, on: s.day, existing: sessions).isEmpty {
                s.recipe = .coolOnly
            }
            sessions.append(s)
        }
        var result = plan
        result.sessions = sessions.sorted { $0.day < $1.day }
        return result
    }

    /// La usuaria se ha saltado una noche: la sesión saltada ocupa el siguiente hueco de sesión
    /// completa y las demás se desplazan un hueco, así se mantiene el orden (A, B…) y el descanso.
    /// La última se coloca en el primer día válido antes del final del plan; si no cabe, se pierde.
    public static func skip(_ day: LocalDay, in plan: Plan, eligibility: Eligibility = .init()) -> Plan {
        var plan = plan
        guard let i = plan.sessions.firstIndex(where: { $0.day == day && $0.status == .planned }) else { return plan }
        let skipped = plan.sessions[i]
        plan.sessions[i].status = .skipped
        guard skipped.recipe.isFullSession else { return plan }
        return shift(skipped, in: plan, eligibility: eligibility)
    }

    /// Coloca una sesión completa que ha perdido su día en el siguiente hueco y corre las demás.
    static func shift(_ moved: ScheduledSession, in plan: Plan, eligibility: Eligibility) -> Plan {
        var plan = plan
        let day = moved.day
        let slots = plan.sessions.indices.filter {
            plan.sessions[$0].day > day && plan.sessions[$0].status == .planned && plan.sessions[$0].recipe.isFullSession
        }
        var carry = moved.recipe
        for slot in slots {
            swap(&carry, &plan.sessions[slot].recipe)
        }
        // `carry` es ahora la última sesión desplazada: busca sitio al final.
        var candidate = (slots.last.map { plan.sessions[$0].day } ?? day).adding(days: 1)
        while candidate <= plan.end {
            if eligibility.blocks(candidate) == nil,
               RuleValidator.canSchedule(carry, on: candidate, existing: plan.sessions).isEmpty {
                plan.sessions.removeAll { $0.day == candidate }
                plan.sessions.append(ScheduledSession(day: candidate, recipe: carry, isDraft: moved.isDraft))
                break
            }
            candidate = candidate.adding(days: 1)
        }
        plan.sessions.sort { $0.day < $1.day }
        return plan
    }

    /// Irritación registrada: pausa de sesiones completas y solo COOL durante `days` días.
    /// La duración es una propuesta de la app; la usuaria la puede cambiar.
    public static func pauseForIrritation(from day: LocalDay, days: Int = 3, in plan: Plan) -> Plan {
        var plan = plan
        let end = day.adding(days: days)
        for i in plan.sessions.indices
        where plan.sessions[i].day >= day && plan.sessions[i].day < end
            && plan.sessions[i].status == .planned && plan.sessions[i].recipe.isFullSession {
            plan.sessions[i].recipe = .coolOnly
        }
        return plan
    }
}

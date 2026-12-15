import DeviceKnowledge

/// Una regla del manual que se ha intentado romper. El mensaje se muestra tal cual a la usuaria.
public enum RuleViolation: Hashable, Sendable, CustomStringConvertible {
    case emptySession
    case sessionTooLong(seconds: Int)
    case groupTooLong(LimitGroup, seconds: Int)
    case tooManyConsecutiveRepeats(DeviceFunction)
    case levelOutOfRange(DeviceFunction, Int)
    case moreThanOneSessionPerDay(LocalDay)
    case fullSessionsOnConsecutiveDays(LocalDay, LocalDay)
    case tooManyFullSessionsInWeek(endingOn: LocalDay, count: Int)
    case blockedByContraindication
    case blockedAfterAestheticProcedure(until: LocalDay)

    /// Explicación de la regla del manual en una frase.
    public var description: String {
        switch self {
        case .emptySession:
            "Una sesión necesita al menos una función."
        case .sessionTooLong:
            "El manual permite como máximo 20 minutos por sesión."
        case .groupTooLong(.radiofrequency, _):
            "Las funciones con radiofrecuencia (CLEAN, IMPORT, RF y EYE) suman como máximo 8 minutos por sesión."
        case .groupTooLong(.nonRadiofrequency, _):
            "EMS y JAW suman como máximo 8 minutos por sesión."
        case .groupTooLong(.cool, _):
            "COOL se usa como máximo 4 minutos."
        case .tooManyConsecutiveRepeats(let f):
            "Puedes repetir \(f.displayName) como máximo 2 veces seguidas."
        case .levelOutOfRange:
            "El aparato tiene 3 niveles de intensidad."
        case .moreThanOneSessionPerDay:
            "El manual permite 1 sesión al día."
        case .fullSessionsOnConsecutiveDays:
            "Las sesiones con funciones distintas de COOL van en noches alternas, nunca dos días seguidos."
        case .tooManyFullSessionsInWeek:
            "Con noches alternas son unas 3 sesiones por semana."
        case .blockedByContraindication:
            "Has indicado una contraindicación del manual. Consulta con tu médico antes de usar el aparato."
        case .blockedAfterAestheticProcedure(let until):
            "Tras una intervención estética hay que esperar al menos 1 mes. Podrás volver a usarlo a partir del \(until)."
        }
    }
}

/// Validador puro. Todo lo que se programa o se registra pasa por aquí.
public enum RuleValidator {

    /// Valida una sesión aislada.
    public static func validate(_ recipe: SessionRecipe) -> [RuleViolation] {
        var v: [RuleViolation] = []
        if recipe.blocks.isEmpty { v.append(.emptySession) }
        if recipe.totalSeconds > SafetyLimits.maxSessionSeconds {
            v.append(.sessionTooLong(seconds: recipe.totalSeconds))
        }
        for group in LimitGroup.allCases {
            let s = recipe.seconds(in: group)
            if s > SafetyLimits.maxSeconds(for: group) {
                v.append(.groupTooLong(group, seconds: s))
            }
        }
        var run = 0
        var previous: DeviceFunction?
        for block in recipe.blocks {
            run = (block.function == previous) ? run + 1 : 1
            previous = block.function
            if run > SafetyLimits.maxConsecutiveRepeatsOfFunction {
                let violation = RuleViolation.tooManyConsecutiveRepeats(block.function)
                if !v.contains(violation) { v.append(violation) }
            }
            if let level = block.level, !DeviceSpec.levels.contains(level) {
                v.append(.levelOutOfRange(block.function, level))
            }
        }
        return v
    }

    /// Valida un calendario completo (planificado o registrado).
    public static func validate(schedule: [ScheduledSession]) -> [RuleViolation] {
        var v: [RuleViolation] = []
        let schedule = schedule.filter { $0.status != .skipped }
        for s in schedule { v += validate(s.recipe) }

        let byDay = Dictionary(grouping: schedule, by: \.day)
        for (day, items) in byDay where items.count > SafetyLimits.maxSessionsPerDay {
            v.append(.moreThanOneSessionPerDay(day))
        }

        let fullDays = Set(schedule.filter(\.recipe.isFullSession).map(\.day)).sorted()
        for (a, b) in zip(fullDays, fullDays.dropFirst())
        where a.days(to: b) < SafetyLimits.minDaysBetweenFullSessions {
            v.append(.fullSessionsOnConsecutiveDays(a, b))
        }
        for (i, end) in fullDays.enumerated() {
            let count = fullDays[...i].filter { $0.days(to: end) < 7 }.count
            if count > SafetyLimits.maxFullSessionsPerRollingWeek {
                v.append(.tooManyFullSessionsInWeek(endingOn: end, count: count))
            }
        }
        return v
    }

    /// ¿Se puede añadir esta sesión el día indicado sin romper nada?
    public static func canSchedule(_ recipe: SessionRecipe, on day: LocalDay,
                                   existing: [ScheduledSession]) -> [RuleViolation] {
        // La sesión candidata sustituye a lo que hubiera ese día.
        let others = existing.filter { $0.day != day }
        let candidate = ScheduledSession(day: day, recipe: recipe)
        return validate(schedule: others + [candidate])
    }
}

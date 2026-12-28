import Foundation
import DeviceKnowledge

public extension LocalDay {
    /// Hasta esta hora de la madrugada sigue contando la noche anterior.
    static let nightCutoffHour = 4

    /// Noche a la que pertenece un momento: a las 00:30 del martes todavía es la noche del lunes.
    static func night(of date: Date, calendar: Calendar = .current) -> LocalDay {
        let day = LocalDay(date, calendar: calendar)
        return calendar.component(.hour, from: date) < nightCutoffHour ? day.adding(days: -1) : day
    }

    /// Noche en curso.
    static var tonight: LocalDay { night(of: .now) }
}

/// Una sesión ya hecha, con la noche real en que se hizo (no el día del plan al que corresponde).
public struct PerformedSession: Hashable, Sendable {
    public var night: LocalDay
    public var isFullSession: Bool

    public init(night: LocalDay, isFullSession: Bool) {
        self.night = night
        self.isFullSession = isFullSession
    }
}

public extension RuleValidator {
    /// ¿Se puede hacer esta sesión esta noche? Cuenta lo que se ha hecho de verdad, sea del día del plan que sea.
    /// Devuelve la regla que lo impide, o nil si se puede.
    static func blocksPerforming(_ recipe: SessionRecipe, on night: LocalDay, performed: [PerformedSession],
                                 eligibility: Eligibility = .init()) -> RuleViolation? {
        if let block = eligibility.blocks(night) { return block }
        if performed.contains(where: { $0.night == night }) { return .moreThanOneSessionPerDay(night) }
        guard recipe.isFullSession else { return nil }
        let fullNights = Set(performed.filter { $0.isFullSession && $0.night < night }.map(\.night))
        if let last = fullNights.max(), last.days(to: night) < SafetyLimits.minDaysBetweenFullSessions {
            return .fullSessionsOnConsecutiveDays(last, night)
        }
        let count = fullNights.filter { $0.days(to: night) < 7 }.count + 1
        if count > SafetyLimits.maxFullSessionsPerRollingWeek {
            return .tooManyFullSessionsInWeek(endingOn: night, count: count)
        }
        return nil
    }
}

public extension PlanEngine {
    /// Sesiones completas de noches anteriores que se quedaron sin hacer, de la más reciente a la más antigua.
    static func missedSessions(in plan: Plan, before night: LocalDay, within days: Int = 7) -> [ScheduledSession] {
        plan.sessions
            .filter { $0.status == .planned && $0.recipe.isFullSession && $0.day < night && $0.day.days(to: night) <= days }
            .sorted { $0.day > $1.day }
    }

    /// Marca como hecha la sesión del plan del día `day`, hecha en realidad la noche `night`.
    ///
    /// Si es una sesión recuperada, ocupa la noche en que se hace: lo que tocaba esa noche ya no se hace
    /// (1 sesión al día) y la noche siguiente queda solo con COOL (noches alternas). Las sesiones completas
    /// que hubiera en esas dos noches se corren a los siguientes huecos, igual que al saltarse una noche.
    static func complete(_ day: LocalDay, on night: LocalDay, in plan: Plan, eligibility: Eligibility = .init()) -> Plan {
        var plan = plan
        guard let i = plan.sessions.firstIndex(where: { $0.day == day && $0.status == .planned }) else { return plan }
        plan.sessions[i].status = .done
        guard day < night else { return plan }
        return clear([(night, .skipped), (night.adding(days: 1), .planned)], in: plan, eligibility: eligibility)
    }

    /// Recupera una sesión registrada la noche `night` que el plan había olvidado: si esa noche sigue
    /// como pendiente, no se marcó al registrarla. Si ya está marcada o aplazada, no cambia nada.
    static func restoreDone(_ recipe: SessionRecipe, on night: LocalDay, in plan: Plan,
                            eligibility: Eligibility = .init()) -> Plan {
        guard recipe.isFullSession,
              let i = plan.sessions.firstIndex(where: { $0.day == night && $0.status == .planned }) else { return plan }
        var plan = plan
        let planned = plan.sessions[i]
        plan.sessions[i].recipe = recipe
        plan.sessions[i].status = .done
        // El plan se rehízo sin contar con ella: la noche siguiente queda solo con COOL.
        guard !planned.recipe.isFullSession else { return plan }
        return clear([(night.adding(days: 1), .planned)], in: plan, eligibility: eligibility)
    }

    /// Deja libres de sesión completa esas noches y corre lo que tuvieran a los siguientes huecos.
    private static func clear(_ nights: [(LocalDay, SessionStatus)], in plan: Plan, eligibility: Eligibility) -> Plan {
        var plan = plan
        for (affected, status) in nights {
            guard let j = plan.sessions.firstIndex(where: { $0.day == affected && $0.status == .planned }) else { continue }
            let displaced = plan.sessions[j]
            plan.sessions[j].status = status
            guard displaced.recipe.isFullSession else { continue }
            plan.sessions[j].recipe = .coolOnly
            plan = shift(displaced, in: plan, eligibility: eligibility)
        }
        return plan
    }
}

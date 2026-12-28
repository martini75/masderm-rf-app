import DeviceKnowledge

public enum SessionStatus: String, Codable, Sendable {
    case planned, done, skipped
}

/// Una sesión colocada en un día concreto del calendario.
public struct ScheduledSession: Hashable, Codable, Sendable, Identifiable {
    public var id: String { "\(day.ordinal)-\(recipe.id)" }
    public var day: LocalDay
    public var recipe: SessionRecipe
    public var status: SessionStatus
    /// Marcado como borrador si el calendario usado no está confirmado (`OfficialCalendar.isDraft`).
    public var isDraft: Bool

    public init(day: LocalDay, recipe: SessionRecipe, status: SessionStatus = .planned, isDraft: Bool = false) {
        self.day = day
        self.recipe = recipe
        self.status = status
        self.isDraft = isDraft
    }

    public var kind: DayKind { recipe.isFullSession ? .full : .coolOnly }
}

/// Tipo de día para el código de color del calendario.
public enum DayKind: String, Codable, Sendable {
    case full, coolOnly, rest
}

/// Un plan generado: lista de sesiones ordenada por día.
public struct Plan: Codable, Sendable, Hashable {
    public var templateID: PlanTemplateID
    public var start: LocalDay
    public var end: LocalDay
    public var sessions: [ScheduledSession]
    public var isDraft: Bool
    /// Primera noche en que se hizo algo del plan: es su día 1. nil si está configurado pero sin empezar.
    public var startedOn: LocalDay? = nil

    /// Día del plan en `day`, contando desde que se empezó de verdad. nil si aún no se ha empezado.
    public func dayNumber(on day: LocalDay) -> Int? {
        startedOn.map { min(max($0.days(to: day) + 1, 1), dayCount) }
    }

    /// Días que dura, desde el día 1 si ya se ha empezado.
    public var dayCount: Int { (startedOn ?? start).days(to: end) + 1 }

    public func session(on day: LocalDay) -> ScheduledSession? {
        sessions.first { $0.day == day }
    }

    public func kind(on day: LocalDay) -> DayKind {
        session(on: day)?.kind ?? .rest
    }

    public var fullSessionCount: Int { sessions.filter(\.recipe.isFullSession).count }
}

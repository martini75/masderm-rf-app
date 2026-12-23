import Foundation
import DeviceKnowledge
import PlanEngine

/// Preferencias de recordatorio de la usuaria.
public struct ReminderPreferences: Hashable, Codable, Sendable {
    public var enabled: Bool
    /// Hora local del aviso (0–23).
    public var hour: Int
    /// Minuto local del aviso (0–59).
    public var minute: Int

    public init(enabled: Bool, hour: Int, minute: Int = 0) {
        self.enabled = enabled
        self.hour = min(max(hour, 0), 23)
        self.minute = min(max(minute, 0), 59)
    }
}

/// Un recordatorio listo para pasarlo a `UNUserNotificationCenter`.
public struct ReminderRequest: Hashable, Sendable, Identifiable {
    public let id: String
    public let day: LocalDay
    public let hour: Int
    public let minute: Int
    public let title: String
    public let body: String

    /// Día de calendario en que suena. Un aviso de madrugada (00:30) es de la noche que empezó el día anterior.
    public var fireDay: LocalDay { hour < LocalDay.nightCutoffHour ? day.adding(days: 1) : day }

    /// Fecha local del aviso.
    public func fireDate(calendar: Calendar = .current) -> Date {
        let start = fireDay.date(calendar: calendar)
        return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: start) ?? start
    }
}

/// Decide qué recordatorios de sesión programar. Lógica pura: no toca el plan ni el sistema.
public enum ReminderPlanner {
    /// Prefijo de los identificadores, para borrar solo nuestros avisos al reprogramar.
    public static let idPrefix = "session-reminder-"
    /// iOS guarda como mucho 64 notificaciones locales pendientes por app.
    /// Dejamos margen para los avisos de la sesión en curso.
    public static let maxPending = 48

    public static func id(for day: LocalDay) -> String { idPrefix + day.description }

    /// - Parameter postponedNight: noche con un aviso «Más tarde hoy» pendiente; esa noche no suena el habitual.
    public static func requests(for plan: Plan?, preferences: ReminderPreferences,
                                now: Date, postponedNight: LocalDay? = nil, calendar: Calendar = .current) -> [ReminderRequest] {
        guard preferences.enabled, let plan else { return [] }
        let today = LocalDay.night(of: now, calendar: calendar)
        return plan.sessions
            .filter { $0.status == .planned && $0.day >= today && $0.day != postponedNight }
            .sorted { $0.day < $1.day }
            .map { request(for: $0, preferences: preferences) }
            .filter { $0.fireDate(calendar: calendar) > now }
            .prefix(maxPending)
            .map { $0 }
    }

    static func request(for session: ScheduledSession, preferences: ReminderPreferences) -> ReminderRequest {
        let text = text(for: session.recipe)
        return ReminderRequest(id: id(for: session.day), day: session.day,
                               hour: preferences.hour, minute: preferences.minute,
                               title: text.title, body: text.body)
    }

    /// Título y texto del aviso de una sesión.
    public static func text(for recipe: SessionRecipe) -> (title: String, body: String) {
        let minutes = recipe.totalSeconds / 60
        let title: String
        let body: String
        if recipe.isFullSession {
            let names = recipe.blocks.map(\.function.displayName)
            title = "Hoy toca la \(recipe.name)"
            body = "\(listText(names)) · \(minutes) min. Ten el aparato cargado y la cara limpia."
        } else {
            title = "Hoy toca solo COOL"
            body = "\(minutes) minutos de frío para calmar y cerrar poros."
        }
        return (title, body)
    }

    /// "RF, EYE, EMS, JAW y COOL".
    static func listText(_ items: [String]) -> String {
        guard items.count > 1 else { return items.first ?? "" }
        return items.dropLast().joined(separator: ", ") + " y " + items.last!
    }
}

/// Posponer el recordatorio de la sesión desde la propia notificación (30 min o 1 h).
public enum ReminderSnooze: Int, CaseIterable, Sendable {
    case halfHour = 30
    case hour = 60

    /// Categoría de las notificaciones de recordatorio: lleva los botones de posponer.
    public static let categoryID = "session-reminder"
    /// Prefijo propio para que reprogramar los recordatorios no borre un aviso pospuesto.
    public static let idPrefix = "session-snooze-"
    /// Clave de `userInfo` con el momento en que sonará el aviso.
    public static let fireDateKey = "fireDate"

    public var minutes: Int { rawValue }
    public var seconds: TimeInterval { TimeInterval(rawValue * 60) }
    public var actionID: String { "snooze-\(rawValue)" }
    public var title: String {
        switch self {
        case .halfHour: "Posponer 30 min"
        case .hour: "Posponer 1 h"
        }
    }

    public init?(actionID: String) {
        guard let match = Self.allCases.first(where: { $0.actionID == actionID }) else { return nil }
        self = match
    }

    /// Un solo aviso pospuesto por día: posponer otra vez sustituye al anterior.
    public static func id(for day: LocalDay) -> String { idPrefix + day.description }
}

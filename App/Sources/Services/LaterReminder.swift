import Foundation
import Observation
import PlanEngine
import Reminders

/// Aviso «Más tarde hoy» de esta noche. La fuente es el propio sistema de notificaciones:
/// así vale igual si se pospuso desde la app o desde la notificación.
@MainActor @Observable
final class LaterReminder {
    static let shared = LaterReminder()

    /// Cuándo va a sonar, si hay uno pendiente para esta noche.
    private(set) var fireDate: Date?

    func refresh() async {
        fireDate = await NotificationService.shared.snoozeDate(for: .tonight)
    }

    /// Vuelve a avisar a esa hora. Devuelve false si no hay permiso de notificaciones.
    func schedule(_ session: ScheduledSession, at date: Date) async -> Bool {
        guard await NotificationService.shared.scheduleSnooze(session, at: date) else { return false }
        await refresh()
        return true
    }

    func cancel() async {
        await NotificationService.shared.cancelSnoozes()
        await refresh()
    }
}

import Foundation
import UserNotifications
import Reminders
import SessionPlayer
import PlanEngine

/// Envoltorio de `UNUserNotificationCenter` para los recordatorios del plan
/// y los avisos de la sesión en curso (pitido de los 2 min, pulsar el botón, apagado).
@MainActor
final class NotificationService: NSObject {
    static let shared = NotificationService()

    /// Se pide cada vez en lugar de guardarlo: así no se comparte entre actores (Swift 6).
    private var center: UNUserNotificationCenter { .current() }

    /// Se llama al arrancar para controlar cómo se ven los avisos con la app abierta.
    func activate() {
        center.delegate = self
        // Botones de la notificación de «empezar rutina»: posponer 30 min o 1 h.
        let actions = ReminderSnooze.allCases.map {
            UNNotificationAction(identifier: $0.actionID, title: $0.title, options: [],
                                 icon: UNNotificationActionIcon(systemImageName: "clock.arrow.circlepath"))
        }
        center.setNotificationCategories([
            UNNotificationCategory(identifier: ReminderSnooze.categoryID, actions: actions, intentIdentifiers: []),
        ])
    }

    // MARK: Permiso

    func authorizationStatus() async -> UNAuthorizationStatus {
        await center.notificationSettings().authorizationStatus
    }

    /// Pide permiso si aún no se ha pedido. Devuelve si se pueden enviar avisos.
    @discardableResult
    func requestAuthorization() async -> Bool {
        switch await authorizationStatus() {
        case .authorized, .provisional, .ephemeral:
            return true
        case .notDetermined:
            return (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        default:
            return false
        }
    }

    // MARK: Recordatorios del plan

    /// Sustituye todos los recordatorios pendientes por los nuevos.
    func replaceReminders(with requests: [ReminderRequest], calendar: Calendar = .current) async {
        await removePending(withPrefix: ReminderPlanner.idPrefix)
        guard !requests.isEmpty, await requestAuthorizationIfAlreadyAllowed() else { return }
        for r in requests {
            let content = UNMutableNotificationContent()
            content.title = r.title
            content.body = r.body
            content.sound = .default
            content.threadIdentifier = "session-reminders"
            content.categoryIdentifier = ReminderSnooze.categoryID
            var comps = calendar.dateComponents([.year, .month, .day], from: r.fireDay.date(calendar: calendar))
            comps.hour = r.hour
            comps.minute = r.minute
            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
            try? await center.add(UNNotificationRequest(identifier: r.id, content: content, trigger: trigger))
        }
    }

    // MARK: Fin de la pausa

    /// Avisa el día elegido para volver tras una pausa. Sustituye al anterior; con nil solo lo quita.
    /// No depende de los recordatorios de sesión: se pide al elegir la pausa.
    func replacePauseEnd(_ date: Date?) async {
        let id = "pause-end"
        center.removePendingNotificationRequests(withIdentifiers: [id])
        guard let date, date > .now, await requestAuthorizationIfAlreadyAllowed() else { return }
        let content = UNMutableNotificationContent()
        content.title = "Hoy termina tu pausa"
        content.body = "Entra y elige cómo quieres seguir."
        content.sound = .default
        let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        try? await center.add(UNNotificationRequest(
            identifier: id, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)))
    }

    // MARK: Sesión en curso

    /// Programa los avisos de la fase actual de la sesión. Sustituye los anteriores.
    /// - Parameters:
    ///   - origin: fecha real del segundo 0 del reloj de la sesión.
    func scheduleSessionAlerts(_ alerts: [SessionAlert], origin: Date, speed: Double = 1) async {
        await cancelSessionAlerts()
        guard await requestAuthorizationIfAlreadyAllowed() else { return }
        for alert in alerts {
            let fire = origin.addingTimeInterval(alert.at / speed)
            let interval = fire.timeIntervalSinceNow
            guard interval > 0.5 else { continue }
            let content = UNMutableNotificationContent()
            content.title = alert.title
            content.body = alert.body
            content.sound = .default
            content.interruptionLevel = .timeSensitive
            content.threadIdentifier = "session-live"
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
            try? await center.add(UNNotificationRequest(identifier: alert.id, content: content, trigger: trigger))
        }
    }

    // MARK: Más tarde hoy

    /// Avisa de la sesión a la hora elegida y pide permiso si aún no se ha pedido.
    /// Sustituye al aviso pospuesto que hubiera. Devuelve false si no se puede avisar.
    func scheduleSnooze(_ session: ScheduledSession, at date: Date) async -> Bool {
        guard await requestAuthorization() else { return false }
        let text = ReminderPlanner.text(for: session.recipe)
        let content = UNMutableNotificationContent()
        content.title = text.title
        content.body = text.body
        content.sound = .default
        content.threadIdentifier = "session-reminders"
        content.categoryIdentifier = ReminderSnooze.categoryID
        content.userInfo = [ReminderSnooze.fireDateKey: date.timeIntervalSince1970]
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, date.timeIntervalSinceNow), repeats: false)
        do {
            try await center.add(UNNotificationRequest(identifier: ReminderSnooze.id(for: session.day),
                                                       content: content, trigger: trigger))
            return true
        } catch {
            return false
        }
    }

    /// Cuándo suena el aviso pospuesto de esa noche. Se lee de lo guardado en el aviso porque
    /// `nextTriggerDate()` de un aviso por intervalo cuenta desde ahora, no desde que se programó.
    func snoozeDate(for day: LocalDay) async -> Date? {
        let id = ReminderSnooze.id(for: day)
        let times = await center.pendingNotificationRequests()
            .filter { $0.identifier == id }
            .compactMap { $0.content.userInfo[ReminderSnooze.fireDateKey] as? Double }
        return times.first.map { Date(timeIntervalSince1970: $0) }
    }

    /// Quita los avisos pospuestos (la sesión ya se ha hecho o se ha saltado).
    func cancelSnoozes() async {
        await removePending(withPrefix: ReminderSnooze.idPrefix)
    }

    func cancelSessionAlerts() async {
        await removePending(withPrefix: SessionAlert.idPrefix)
        let delivered = await center.deliveredNotifications()
            .map(\.request.identifier)
            .filter { $0.hasPrefix(SessionAlert.idPrefix) }
        center.removeDeliveredNotifications(withIdentifiers: delivered)
    }

    // MARK: Utilidades

    /// No pide permiso: solo comprueba que ya lo hay.
    private func requestAuthorizationIfAlreadyAllowed() async -> Bool {
        switch await authorizationStatus() {
        case .authorized, .provisional, .ephemeral: true
        default: false
        }
    }

    private func removePending(withPrefix prefix: String) async {
        let ids = await center.pendingNotificationRequests()
            .map(\.identifier)
            .filter { $0.hasPrefix(prefix) }
        center.removePendingNotificationRequests(withIdentifiers: ids)
    }
}

// Con las variantes `async` de estos métodos, Swift avisa a iOS de que ha terminado desde un hilo
// cualquiera y UIKit cierra la app («Call must be made on main thread») al tocar un recordatorio.
// Por eso se usan las de `completionHandler`, que se llama siempre en el hilo principal.
extension NotificationService: UNUserNotificationCenterDelegate {
    /// Con la app abierta: los avisos de la sesión solo suenan (la pantalla ya lo muestra);
    /// los recordatorios se ven como siempre.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            willPresent notification: UNNotification,
                                            withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        let isSessionAlert = notification.request.identifier.hasPrefix(SessionAlert.idPrefix)
        nonisolated(unsafe) let finish = completionHandler
        DispatchQueue.main.async { finish(isSessionAlert ? [.sound] : [.banner, .list, .sound]) }
    }

    /// «Posponer 30 min» o «Posponer 1 h»: vuelve a avisar pasado ese tiempo con el mismo texto
    /// y los mismos botones, así se puede posponer otra vez. Tocar el aviso solo abre la app.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            didReceive response: UNNotificationResponse,
                                            withCompletionHandler completionHandler: @escaping () -> Void) {
        nonisolated(unsafe) let finish = completionHandler
        guard let request = Self.snoozeRequest(for: response) else {
            DispatchQueue.main.async { finish() }
            return
        }
        center.add(request) { _ in DispatchQueue.main.async { finish() } }
    }

    /// El aviso pospuesto que toca programar, o nil si no se ha pulsado un botón de posponer.
    private nonisolated static func snoozeRequest(for response: UNNotificationResponse) -> UNNotificationRequest? {
        guard let snooze = ReminderSnooze(actionID: response.actionIdentifier) else { return nil }
        let request = response.notification.request
        let day = request.identifier
            .replacingOccurrences(of: ReminderPlanner.idPrefix, with: "")
            .replacingOccurrences(of: ReminderSnooze.idPrefix, with: "")
        guard let content = request.content.mutableCopy() as? UNMutableNotificationContent else { return nil }
        content.categoryIdentifier = ReminderSnooze.categoryID
        content.userInfo = [ReminderSnooze.fireDateKey: Date.now.addingTimeInterval(snooze.seconds).timeIntervalSince1970]
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: snooze.seconds, repeats: false)
        return UNNotificationRequest(identifier: ReminderSnooze.idPrefix + day, content: content, trigger: trigger)
    }
}

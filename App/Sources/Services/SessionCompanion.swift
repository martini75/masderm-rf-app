import Foundation
import SessionPlayer

/// Lleva la sesión guiada fuera de la pantalla: Live Activity y avisos en segundo plano.
///
/// La vista le avisa cada vez que cambia el temporizador. Las llamadas al sistema
/// son asíncronas, así que se encadenan para que lleguen en orden.
@MainActor
final class SessionCompanion {
    private let live = SessionLiveActivity()
    private let notifications = NotificationService.shared
    private var chain: Task<Void, Never>?
    /// En el modo demo del tutorial no se crea Live Activity ni se programan avisos.
    let enabled: Bool

    init(enabled: Bool) { self.enabled = enabled }

    /// - Parameters:
    ///   - origin: fecha real del segundo 0 del reloj de la sesión.
    ///   - now: segundo actual del reloj de la sesión.
    func playerChanged(_ player: SessionPlayer, origin: Date, now: Double, speed: Double = 1) {
        guard enabled, let state = player.liveState(origin: origin, speed: speed) else { return }
        let alerts = player.upcomingAlerts(after: now)
        let name = player.recipe.name
        enqueue { [live, notifications] in
            if state.stage == .finished {
                await notifications.cancelSessionAlerts()
                // La app ya está pidiendo el registro: en la pantalla bloqueada no queda nada que hacer.
                await SessionLiveActivity.endAll()
            } else {
                await live.sync(state, sessionName: name)
                // La primera vez pide permiso; después solo comprueba.
                await notifications.requestAuthorization()
                await notifications.scheduleSessionAlerts(alerts, origin: origin, speed: speed)
            }
        }
    }

    /// La usuaria cierra la sesión antes de terminar.
    func close() {
        guard enabled else { return }
        enqueue { [notifications] in
            await notifications.cancelSessionAlerts()
            await SessionLiveActivity.endAll()
        }
    }

    private func enqueue(_ work: @escaping @MainActor () async -> Void) {
        let previous = chain
        chain = Task { @MainActor in
            await previous?.value
            await work()
        }
    }
}

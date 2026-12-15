import Foundation
import ActivityKit
import SessionPlayer

/// Arranca, actualiza y cierra la Live Activity del temporizador.
///
/// La cuenta atrás la pinta iOS a partir de fechas absolutas, así que sigue bien
/// en la pantalla bloqueada aunque la app esté en segundo plano.
@MainActor
final class SessionLiveActivity {
    private var activity: Activity<SessionActivityAttributes>?

    /// Refleja el estado actual del temporizador. La primera llamada crea la Live Activity.
    func sync(_ state: LiveSessionState, sessionName: String) async {
        let content = ActivityContent(state: state, staleDate: staleDate(for: state),
                                      relevanceScore: state.stage == .awaitingButton ? 100 : 50)
        if let activity {
            await activity.update(content)
            return
        }
        guard ActivityAuthorizationInfo().areActivitiesEnabled, state.stage != .finished else { return }
        activity = try? Activity.request(attributes: SessionActivityAttributes(sessionName: sessionName),
                                         content: content, pushType: nil)
    }

    /// Cierra la Live Activity. Al terminar la sesión se deja unos minutos en la pantalla bloqueada.
    func end(final state: LiveSessionState?, immediately: Bool) async {
        guard let activity else { return }
        let content = state.map { ActivityContent(state: $0, staleDate: nil) }
        await activity.end(content, dismissalPolicy: immediately ? .immediate : .after(.now.addingTimeInterval(10 * 60)))
        self.activity = nil
    }

    /// Cierra Live Activities que se quedaron abiertas (p. ej. si se cerró la app a la fuerza).
    static func endOrphans() async {
        for activity in Activity<SessionActivityAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }

    /// Cuando la cuenta atrás llega a 0 sin que la app lo sepa (está en segundo plano),
    /// el widget pasa a la vista de "ya ha terminado".
    private func staleDate(for state: LiveSessionState) -> Date? {
        switch state.stage {
        case .running, .awaitingButton: state.countdownEnd
        case .deviceOff, .finished: nil
        }
    }
}

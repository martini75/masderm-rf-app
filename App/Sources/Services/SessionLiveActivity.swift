import Foundation
import ActivityKit
import SessionPlayer

/// Arranca, actualiza y cierra la Live Activity del temporizador.
///
/// La cuenta atrás la pinta iOS a partir de fechas absolutas, así que sigue bien
/// en la pantalla bloqueada aunque la app esté en segundo plano.
@MainActor
final class SessionLiveActivity {
    /// Se guarda solo el id: `Activity` no es Sendable, así que en cada llamada se busca
    /// una copia local que sí se puede pasar a las funciones asíncronas de ActivityKit (Swift 6).
    private var activityID: String?

    /// `nonisolated` y con un `String` de argumento: el resultado sale "desconectado"
    /// y se puede enviar a ActivityKit sin el error "sending risks causing data races".
    private nonisolated static func find(_ id: String?) -> Activity<SessionActivityAttributes>? {
        guard let id else { return nil }
        return Activity<SessionActivityAttributes>.activities.first { $0.id == id }
    }

    /// Refleja el estado actual del temporizador. La primera llamada crea la Live Activity.
    func sync(_ state: LiveSessionState, sessionName: String) async {
        let content = ActivityContent(state: state, staleDate: staleDate(for: state),
                                      relevanceScore: state.stage == .awaitingButton ? 100 : 50)
        if let activity = Self.find(activityID) {
            await activity.update(content)
            return
        }
        guard ActivityAuthorizationInfo().areActivitiesEnabled, state.stage != .finished else { return }
        activityID = (try? Activity.request(attributes: SessionActivityAttributes(sessionName: sessionName),
                                            content: content, pushType: nil))?.id
    }

    /// Quita de la pantalla bloqueada la Live Activity de la sesión.
    ///
    /// Las quita todas y no solo la de `activityID`: nunca hay más de una sesión a la vez, y así tampoco
    /// queda la de antes si la app se cerró a la fuerza y se ha retomado la sesión.
    static func endAll() async {
        for activity in Activity<SessionActivityAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }

    /// Cuando la cuenta atrás llega a 0 sin que la app lo sepa (está en segundo plano),
    /// el widget pasa a la vista de "ya ha terminado".
    private func staleDate(for state: LiveSessionState) -> Date? {
        switch state.stage {
        case .running, .awaitingButton: state.countdownEnd
        case .deviceOff, .paused, .finished: nil
        }
    }
}

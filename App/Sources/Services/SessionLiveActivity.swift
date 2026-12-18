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

    /// Cierra la Live Activity. Al terminar la sesión se deja unos minutos en la pantalla bloqueada.
    func end(final state: LiveSessionState?, immediately: Bool) async {
        guard let activity = Self.find(activityID) else { return }
        let content = state.map { ActivityContent(state: $0, staleDate: nil) }
        await activity.end(content, dismissalPolicy: immediately ? .immediate : .after(.now.addingTimeInterval(10 * 60)))
        activityID = nil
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
        case .deviceOff, .paused, .finished: nil
        }
    }
}

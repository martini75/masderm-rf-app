// Compartido entre la app y la extensión de widgets: los dos lados tienen que
// ver exactamente el mismo tipo para que la Live Activity funcione.
#if canImport(ActivityKit)
import ActivityKit
import SessionPlayer

/// Live Activity del temporizador de la sesión guiada.
struct SessionActivityAttributes: ActivityAttributes {
    /// Lo que cambia durante la sesión: función, fase y cuenta atrás.
    typealias ContentState = LiveSessionState

    /// Lo que no cambia: el nombre de la sesión ("Sesión A").
    var sessionName: String
}
#endif

import SwiftUI
import WidgetKit

/// Extensión de widgets. De momento solo la Live Activity de la sesión;
/// los widgets de pantalla de inicio (hito 8) se añadirán aquí.
@main
struct MasdermWidgets: WidgetBundle {
    var body: some Widget {
        SessionLiveActivityWidget()
    }
}

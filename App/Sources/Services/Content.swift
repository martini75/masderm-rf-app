import Foundation
import Brand
import DeviceKnowledge

/// Contenido versionado (JSON) que Masderm puede actualizar sin tocar código, y que llega por
/// aire sin pasar por TestFlight (ver UpdateCenter).
struct TutorialContent: Codable {
    struct Part: Codable, Identifiable, Hashable { let id: String; let name: String; let text: String }
    struct Section: Codable, Identifiable, Hashable {
        let id: String
        let title: String
        let icon: String
        let body: String?
        let steps: [String]?
        let videoID: String?
        let parts: [Part]?
    }
    struct FAQ: Codable, Hashable, Identifiable { var id: String { q }; let q: String; let a: String }

    let version: Int
    let source: String
    let sections: [Section]
    let faq: [FAQ]
    /// Cómo mover el aparato en cada función, a la vista durante la sesión.
    struct MovementGuide: Codable, Hashable {
        /// Resumen del movimiento.
        let movement: String
        /// Zona por zona, en el orden en que se trabajan.
        let steps: [String]
        let note: String?
        /// Nombre de la imagen en Assets.xcassets.
        let image: String?
    }

    /// Clave: nombre de la función en el aparato, p. ej. "RF".
    let movements: [String: MovementGuide]?

    func movementGuide(for function: DeviceFunction) -> MovementGuide? {
        movements?[function.rawValue]
    }
}

/// Punto único de acceso al contenido. Lee de `UpdateCenter`, que da el JSON descargado por
/// aire si lo hay y, si no, el que trae la compilación. Como `UpdateCenter` es @Observable,
/// las vistas que leen esto se redibujan solas cuando llega contenido nuevo.
@MainActor enum ContentLoader {
    static var brand: BrandConfig { UpdateCenter.shared.brand }
    static var products: [Product] { UpdateCenter.shared.products }
    static var tutorial: TutorialContent? { UpdateCenter.shared.tutorial }
}

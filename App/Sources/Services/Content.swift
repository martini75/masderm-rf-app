import Foundation
import Brand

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
}

/// Punto único de acceso al contenido. Lee de `UpdateCenter`, que da el JSON descargado por
/// aire si lo hay y, si no, el que trae la compilación. Como `UpdateCenter` es @Observable,
/// las vistas que leen esto se redibujan solas cuando llega contenido nuevo.
@MainActor enum ContentLoader {
    static var brand: BrandConfig { UpdateCenter.shared.brand }
    static var products: [Product] { UpdateCenter.shared.products }
    static var tutorial: TutorialContent? { UpdateCenter.shared.tutorial }
}

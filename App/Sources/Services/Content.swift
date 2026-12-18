import Foundation
import Brand
import DeviceKnowledge

/// Contenido versionado (JSON) que Masderm puede actualizar sin tocar código.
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

enum ContentLoader {
    static func load<T: Decodable>(_ name: String, as type: T.Type) -> T? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    static var brand: BrandConfig { load("brand", as: BrandConfig.self) ?? .fallback }
    static var products: [Product] { load("products", as: [Product].self) ?? [] }
    static var tutorial: TutorialContent? { load("tutorial", as: TutorialContent.self) }
}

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
    /// Guía de movimientos por función (clave: nombre del aparato, p. ej. "RF").
    let movements: [String: [String]]?
    /// true mientras sean las indicaciones genéricas del manual y no la guía definitiva.
    let movementsProvisional: Bool?

    func movementSteps(for function: DeviceFunction) -> [String] {
        movements?[function.rawValue] ?? []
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

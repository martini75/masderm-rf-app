import Foundation

/// Capa de marca blanca. Todo lo que Masderm querría cambiar vive aquí y en los archivos
/// de contenido (brand.json, products.json, tutorial.json), nunca en las vistas.
public struct BrandConfig: Codable, Sendable, Hashable {
    public struct Palette: Codable, Sendable, Hashable {
        public var brandCoral: String
        public var brandCoralSoft: String
        public var brandCoralDeep: String
        public var brandStar: String
        public var surface: String
        public var surfaceMuted: String
        public var ink: String
        public var inkSecondary: String
    }

    public struct Typography: Codable, Sendable, Hashable {
        /// nil = SF Pro (sistema) hasta que Masderm facilite su tipografía con licencia.
        public var fontFamily: String?
        public var sectionTitleTracking: Double
        public var uppercaseSectionTitles: Bool
    }

    public struct Video: Codable, Sendable, Hashable, Identifiable {
        public var id: String
        public var title: String
        public var url: URL
        public var poster: URL
        public var placement: [String]
        /// Capítulos por función: función → segundo de inicio. Editables en el contenido.
        public var chapters: [String: Double]?
    }

    public struct HelpArticle: Codable, Sendable, Hashable, Identifiable {
        public var id: String
        public var title: String
        public var url: URL?
    }

    public var brandName: String
    public var appName: String
    public var isOfficial: Bool
    public var palette: Palette
    public var typography: Typography
    public var cornerRadius: Double
    public var supportEmail: String
    public var shopURL: URL
    public var productPageURL: URL
    public var videos: [Video]
    public var helpArticles: [HelpArticle]

    public static func load(from data: Data) throws -> BrandConfig {
        try JSONDecoder().decode(BrandConfig.self, from: data)
    }
}

public struct Product: Codable, Sendable, Hashable, Identifiable {
    public var id: String
    public var name: String
    public var subtitle: String
    public var url: URL?
    /// Foto del producto (la misma de la tienda). nil = icono genérico.
    public var imageURL: URL?
    /// Consumo estimado por sesión en ml. nil hasta tener el dato real.
    public var mlPerSession: Double?
    public var sizeML: Double?
}

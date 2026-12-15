import Foundation

public extension BrandConfig {
    /// Valores por defecto (paleta medida sobre masderm.com). La app carga brand.json encima.
    static let fallback = BrandConfig(
        brandName: "Masderm",
        appName: "Masderm RF",
        isOfficial: false,
        palette: .init(brandCoral: "#D6595D", brandCoralSoft: "#DF7468", brandCoralDeep: "#C24E4E",
                       brandStar: "#EA5A4F", surface: "#FFFFFF", surfaceMuted: "#F5F5F5",
                       ink: "#111111", inkSecondary: "#6B6B6B"),
        typography: .init(fontFamily: nil, sectionTitleTracking: 1.5, uppercaseSectionTitles: true),
        cornerRadius: 3,
        supportEmail: "hello@masderm.com",
        shopURL: URL(string: "https://masderm.com")!,
        productPageURL: URL(string: "https://masderm.com")!,
        videos: [],
        helpArticles: []
    )
}

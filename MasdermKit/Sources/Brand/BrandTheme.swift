#if canImport(SwiftUI)
import SwiftUI

public extension Color {
    /// Crea un color a partir de "#RRGGBB".
    init(hex: String) {
        let s = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        let v = UInt64(s, radix: 16) ?? 0
        self.init(.sRGB,
                  red: Double((v >> 16) & 0xFF) / 255,
                  green: Double((v >> 8) & 0xFF) / 255,
                  blue: Double(v & 0xFF) / 255,
                  opacity: 1)
    }
}

/// Tema de SwiftUI construido a partir de BrandConfig. Las vistas solo usan esto.
public struct BrandTheme: Sendable {
    public let config: BrandConfig

    public init(config: BrandConfig) { self.config = config }

    public var coral: Color { Color(hex: config.palette.brandCoral) }
    public var coralSoft: Color { Color(hex: config.palette.brandCoralSoft) }
    public var coralDeep: Color { Color(hex: config.palette.brandCoralDeep) }
    public var star: Color { Color(hex: config.palette.brandStar) }
    public var surface: Color { Color(hex: config.palette.surface) }
    public var surfaceMuted: Color { Color(hex: config.palette.surfaceMuted) }
    public var ink: Color { Color(hex: config.palette.ink) }
    public var inkSecondary: Color { Color(hex: config.palette.inkSecondary) }
    public var radius: CGFloat { config.cornerRadius }

    public func font(_ style: Font.TextStyle, weight: Font.Weight = .regular) -> Font {
        if let family = config.typography.fontFamily {
            return .custom(family, size: UIFontMetricsSize.size(for: style), relativeTo: style).weight(weight)
        }
        return .system(style, design: .default, weight: weight)
    }
}

enum UIFontMetricsSize {
    static func size(for style: Font.TextStyle) -> CGFloat {
        switch style {
        case .largeTitle: 34
        case .title: 28
        case .title2: 22
        case .title3: 20
        case .headline, .body: 17
        case .callout: 16
        case .subheadline: 15
        case .footnote: 13
        case .caption: 12
        case .caption2: 11
        @unknown default: 17
        }
    }
}

private struct BrandThemeKey: EnvironmentKey {
    static let defaultValue: BrandTheme? = nil
}

public extension EnvironmentValues {
    var brand: BrandTheme {
        get { self[BrandThemeKey.self] ?? BrandTheme(config: .fallback) }
        set { self[BrandThemeKey.self] = newValue }
    }
}

// MARK: - Componentes con el look de masderm.com

/// Título de sección en MAYÚSCULAS, peso regular y algo de espaciado.
public struct SectionTitle: View {
    @Environment(\.brand) private var brand
    let text: String
    public init(_ text: String) { self.text = text }
    public var body: some View {
        Text(brand.config.typography.uppercaseSectionTitles ? text.uppercased() : text)
            .font(brand.font(.subheadline))
            .tracking(brand.config.typography.sectionTitleTracking)
            .foregroundStyle(brand.ink)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Botón principal: rectangular, ancho completo, coral, texto blanco en mayúsculas.
public struct BrandPrimaryButtonStyle: ButtonStyle {
    @Environment(\.brand) private var brand
    @Environment(\.isEnabled) private var isEnabled
    public init() {}
    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .textCase(.uppercase)
            .font(brand.font(.subheadline, weight: .semibold))
            .tracking(1)
            .frame(maxWidth: .infinity, minHeight: 50)
            .foregroundStyle(.white)
            .background(isEnabled ? (configuration.isPressed ? brand.coralDeep : brand.coral) : brand.inkSecondary.opacity(0.4))
            .clipShape(RoundedRectangle(cornerRadius: brand.radius))
    }
}

/// Botón secundario: blanco con texto negro y borde fino.
public struct BrandSecondaryButtonStyle: ButtonStyle {
    @Environment(\.brand) private var brand
    public init() {}
    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .textCase(.uppercase)
            .font(brand.font(.subheadline, weight: .semibold))
            .tracking(1)
            .frame(maxWidth: .infinity, minHeight: 50)
            .foregroundStyle(brand.ink)
            .background(configuration.isPressed ? brand.surfaceMuted : brand.surface)
            .overlay(RoundedRectangle(cornerRadius: brand.radius).stroke(brand.ink, lineWidth: 1))
    }
}

public extension ButtonStyle where Self == BrandPrimaryButtonStyle {
    static var brandPrimary: BrandPrimaryButtonStyle { .init() }
}

public extension ButtonStyle where Self == BrandSecondaryButtonStyle {
    static var brandSecondary: BrandSecondaryButtonStyle { .init() }
}

/// Etiqueta pequeña coral con texto blanco (como "AGOTADO" en la web).
public struct BrandTag: View {
    @Environment(\.brand) private var brand
    let text: String
    public init(_ text: String) { self.text = text }
    public var body: some View {
        Text(text.uppercased())
            .font(brand.font(.caption2, weight: .semibold))
            .tracking(0.8)
            .padding(.horizontal, 6).padding(.vertical, 3)
            .foregroundStyle(.white)
            .background(brand.coralDeep)
    }
}
#endif

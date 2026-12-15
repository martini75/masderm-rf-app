// Fuente: manual oficial del RF Face Device Plus (modelo JC-F2610).
// No cambies estos datos sin volver a mirar el manual.

/// Las 7 funciones del aparato, en el orden en que el botón de encendido las recorre.
public enum DeviceFunction: String, CaseIterable, Codable, Sendable, Identifiable, Hashable {
    case clean = "CLEAN"
    case importing = "IMPORT"
    case rf = "RF"
    case eye = "EYE"
    case ems = "EMS"
    case jaw = "JAW"
    case cool = "COOL"

    public var id: String { rawValue }

    /// Nombre tal y como aparece en el aparato.
    public var displayName: String { rawValue }

    /// Grupo que cuenta para los límites de seguridad.
    public var limitGroup: LimitGroup {
        switch self {
        case .clean, .importing, .rf, .eye: .radiofrequency
        case .ems, .jaw: .nonRadiofrequency
        case .cool: .cool
        }
    }

    public var usesRadiofrequency: Bool { limitGroup == .radiofrequency }

    /// Todas vibran salvo COOL.
    public var vibrates: Bool { self != .cool }

    /// COOL no tiene niveles.
    public var hasLevels: Bool { self != .cool }

    public var technologies: [String] {
        switch self {
        case .clean: ["RF", "Vibración de alta frecuencia", "Ion positivo", "LED roja"]
        case .importing: ["RF", "Vibración pulsada", "Ion negativo", "LED roja"]
        case .rf: ["RF", "EMS", "Vibración pulsada", "LED roja"]
        case .eye: ["RF", "EMS de frecuencia variable", "Vibración larga", "LED roja"]
        case .ems: ["EMS de frecuencia variable", "Vibración larga", "LED roja"]
        case .jaw: ["EMS", "Vibración larga", "LED roja"]
        case .cool: ["Frío a 16 °C"]
        }
    }

    public var zone: TreatmentZone {
        switch self {
        case .clean, .importing, .rf, .ems: .faceAndNeck
        case .eye: .eyeContour
        case .jaw: .neckAndJaw
        case .cool: .faceAndContour
        }
    }

    /// Identificador del producto recomendado en el catálogo (BrandConfig / products.json).
    public var recommendedProductID: String? {
        switch self {
        case .clean: "rf-cleanmas"
        case .importing, .rf, .ems, .jaw: "rf-facial-cream"
        case .eye: "rf-eyemas"
        case .cool: nil // Opcional: RF Eyemas o Sérum Trifásico.
        }
    }

    public var optionalProductIDs: [String] {
        self == .cool ? ["rf-eyemas", "serum-trifasico"] : []
    }

    public var usageNote: String? {
        switch self {
        case .clean: "Con disco de algodón si hay maquillaje. No necesita aclarado."
        case .eye: "Solo contorno de ojos. Nunca sobre el párpado superior ni el globo ocular."
        case .cool: "Frío a 16 °C, sin vibración ni niveles. Puede usarse a diario."
        default: nil
        }
    }

    /// Siguiente función en el ciclo del aparato (tras COOL se apaga).
    public var next: DeviceFunction? {
        let all = Self.allCases
        guard let i = all.firstIndex(of: self), i + 1 < all.count else { return nil }
        return all[i + 1]
    }
}

public enum LimitGroup: String, Codable, Sendable, CaseIterable {
    case radiofrequency
    case nonRadiofrequency
    case cool
}

public enum TreatmentZone: String, Codable, Sendable {
    case faceAndNeck, eyeContour, neckAndJaw, faceAndContour

    public var displayName: String {
        switch self {
        case .faceAndNeck: "Rostro y cuello"
        case .eyeContour: "Solo contorno de ojos"
        case .neckAndJaw: "Cuello y mandíbula"
        case .faceAndContour: "Rostro y contorno"
        }
    }
}

// Fuente: manual oficial, apartado de contraindicaciones y precauciones.

/// Causas exactas del manual. Si la usuaria marca alguna, la app no planifica sesiones con el aparato.
public enum Contraindication: String, CaseIterable, Codable, Sendable, Identifiable {
    case pregnancyBreastfeedingOrMinor
    case implantedMedicalDevice
    case arrhythmiaOrHeartDisease
    case skinAllergyOrDisease
    case systemicDisease
    case metalImplantsPiercingsOrLesions
    case radiotherapyOrChemotherapy
    case heatSensitiveDisease

    public var id: String { rawValue }

    public var question: String {
        switch self {
        case .pregnancyBreastfeedingOrMinor:
            "¿Estás embarazada, en periodo de lactancia o eres menor de edad?"
        case .implantedMedicalDevice:
            "¿Llevas algún dispositivo médico electrónico, marcapasos o desfibrilador?"
        case .arrhythmiaOrHeartDisease:
            "¿Tienes arritmia o una cardiopatía grave?"
        case .skinAllergyOrDisease:
            "¿Tienes alergias o enfermedades de la piel (úlceras, eczema, quemaduras, cicatrización anormal)?"
        case .systemicDisease:
            "¿Tienes diabetes, lupus, porfiria, insuficiencia cardíaca congestiva, enfermedades hemorrágicas o inmunosupresión?"
        case .metalImplantsPiercingsOrLesions:
            "¿Tienes implantes metálicos, piercings o lesiones sospechosas en la zona?"
        case .radiotherapyOrChemotherapy:
            "¿Estás recibiendo radioterapia o quimioterapia?"
        case .heatSensitiveDisease:
            "¿Tienes alguna enfermedad sensible al calor, como el herpes simple recurrente?"
        }
    }
}

public enum ForbiddenZone: String, CaseIterable, Codable, Sendable {
    case wounds, plasticImplants, mouth, upperEyelid, eyeball, laryngealGanglion, lymphNodes

    public var displayName: String {
        switch self {
        case .wounds: "Heridas"
        case .plasticImplants: "Zonas con implantes plásticos"
        case .mouth: "Boca"
        case .upperEyelid: "Párpado superior"
        case .eyeball: "Globo ocular"
        case .laryngealGanglion: "Ganglio laríngeo (nuez)"
        case .lymphNodes: "Ganglios linfáticos"
        }
    }
}

public enum UsageGuide {
    public static let steps: [String] = [
        "Enciende el aparato manteniendo pulsado el botón unos segundos.",
        "Aplica producto suficiente en la zona.",
        "Desliza el cabezal despacio, con movimientos ascendentes y circulares, sin detenerte en un punto y evitando la nuez.",
        "Termina apagando el aparato o dejando que COOL se apague solo.",
        "Limpia el cabezal con un paño húmedo.",
        "Masajea el producto sobrante hasta que se absorba.",
        "Sigue con tu rutina habitual.",
    ]

    public static let afterCare: [String] = [
        "Usa protección solar a la mañana siguiente.",
        "Evita productos muy irritantes el mismo día, salvo si solo usas COOL.",
    ]

    public static let maintenance: [String] = [
        "Limpia con un algodón o una toalla ligeramente húmedos.",
        "Nunca lo sumerjas ni lo laves con agua.",
        "Nada de alcohol, abrasivos, alcalinos, disolventes ni quitaesmalte.",
        "Guárdalo en su caja, lejos de la humedad, el calor y los niños.",
    ]

    public static let supportEmail = "hello@masderm.com"

    public static let legalNotice =
        "App no oficial. No sustituye el consejo médico. Sigue siempre el manual del aparato."
}

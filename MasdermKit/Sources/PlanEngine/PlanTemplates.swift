import DeviceKnowledge

public enum PlanTemplateID: String, Codable, Sendable, CaseIterable, Identifiable {
    case official, initiation, firmness, antiWrinkle, ovalAndNeck, eyeContour, maintenance, coolOnly
    public var id: String { rawValue }
}

/// Calendario de 4 semanas del manual (lunes a domingo) como datos configurables.
///
/// PENDIENTE: el manual trae la asignación exacta por día, pero aún no la tenemos.
/// Mientras tanto se usa un borrador: A y B alternas en noches alternas (lunes, miércoles
/// y viernes) y COOL el resto de días. Cuando llegue el dato, cambia solo `pattern`
/// y pon `isDraft` a false.
public struct OfficialCalendar: Codable, Sendable, Hashable {
    public enum Entry: String, Codable, Sendable { case a = "A", b = "B", cool = "COOL", rest = "-" }

    /// 28 entradas, empezando en lunes.
    public var pattern: [Entry]
    public var isDraft: Bool

    public init(pattern: [Entry], isDraft: Bool) {
        precondition(pattern.count == 28, "El calendario del manual tiene 4 semanas de 7 días")
        self.pattern = pattern
        self.isDraft = isDraft
    }

    public static let draft = OfficialCalendar(pattern: [
        .a, .cool, .b, .cool, .a, .cool, .cool,
        .b, .cool, .a, .cool, .b, .cool, .cool,
        .a, .cool, .b, .cool, .a, .cool, .cool,
        .b, .cool, .a, .cool, .b, .cool, .cool,
    ], isDraft: true)

    func recipe(for entry: Entry, level: Int) -> SessionRecipe? {
        switch entry {
        case .a: SessionRecipe.officialA.withLevel(level)
        case .b: SessionRecipe.officialB.withLevel(level)
        case .cool: SessionRecipe.coolOnly
        case .rest: nil
        }
    }
}

public struct PlanTemplate: Sendable, Identifiable, Hashable {
    public let id: PlanTemplateID
    public let name: String
    public let summary: String
    /// Sesiones completas que se van alternando.
    public let rotation: [SessionRecipe]
    /// Días preferidos para las sesiones completas (1 = lunes … 7 = domingo).
    public let defaultWeekdays: Set<Int>
    /// COOL en los días sin sesión completa.
    public let coolOnOtherDays: Bool
    public let defaultWeeks: Int
    /// Nivel fijo (Iniciación va siempre en nivel 1).
    public let fixedLevel: Int?

    public static let all: [PlanTemplate] = [
        PlanTemplate(id: .official, name: "Oficial Masderm",
                     summary: "El calendario de 4 semanas del manual: Sesión A y Sesión B en noches alternas y COOL el resto de días.",
                     rotation: [.officialA, .officialB], defaultWeekdays: [1, 3, 5],
                     coolOnOtherDays: true, defaultWeeks: 4, fixedLevel: nil),
        PlanTemplate(id: .initiation, name: "Iniciación",
                     summary: "2 semanas en nivel 1 para que tu piel se acostumbre.",
                     rotation: [.officialA, .officialB], defaultWeekdays: [1, 3, 5],
                     coolOnOtherDays: true, defaultWeeks: 2, fixedLevel: 1),
        PlanTemplate(id: .firmness, name: "Firmeza",
                     summary: "Más minutos de RF dentro del máximo de 8 por sesión.",
                     rotation: [SessionRecipe(id: "firmeza", name: "Firmeza", functions: [.rf, .rf, .ems, .jaw, .cool]),
                                .officialB],
                     defaultWeekdays: [1, 3, 5], coolOnOtherDays: true, defaultWeeks: 4, fixedLevel: nil),
        PlanTemplate(id: .antiWrinkle, name: "Antiarrugas",
                     summary: "Combina RF y EYE con EMS, siempre dentro de los límites del manual.",
                     rotation: [SessionRecipe(id: "antiarrugas", name: "Antiarrugas", functions: [.rf, .eye, .ems, .ems, .cool]),
                                .officialB],
                     defaultWeekdays: [1, 3, 5], coolOnOtherDays: true, defaultWeeks: 4, fixedLevel: nil),
        PlanTemplate(id: .ovalAndNeck, name: "Óvalo y cuello",
                     summary: "Prioriza JAW y EMS.",
                     rotation: [SessionRecipe(id: "ovalo", name: "Óvalo y cuello", functions: [.rf, .importing, .jaw, .jaw, .cool]),
                                SessionRecipe(id: "ovalo-b", name: "Óvalo y cuello B", functions: [.clean, .rf, .jaw, .ems, .cool])],
                     defaultWeekdays: [1, 3, 5], coolOnOtherDays: true, defaultWeeks: 4, fixedLevel: nil),
        PlanTemplate(id: .eyeContour, name: "Contorno de ojos",
                     summary: "Prioriza EYE, con RF Eyemas.",
                     rotation: [SessionRecipe(id: "ojos", name: "Contorno de ojos", functions: [.eye, .eye, .ems, .jaw, .cool]),
                                .officialA],
                     defaultWeekdays: [1, 3, 5], coolOnOtherDays: true, defaultWeeks: 4, fixedLevel: nil),
        PlanTemplate(id: .maintenance, name: "Mantenimiento",
                     summary: "2 sesiones a la semana para mantener resultados.",
                     rotation: [.officialA, .officialB], defaultWeekdays: [2, 5],
                     coolOnOtherDays: true, defaultWeeks: 8, fixedLevel: nil),
        PlanTemplate(id: .coolOnly, name: "Solo COOL",
                     summary: "4 minutos de frío a diario. Sin radiofrecuencia ni EMS.",
                     rotation: [], defaultWeekdays: [],
                     coolOnOtherDays: true, defaultWeeks: 4, fixedLevel: nil),
    ]

    public static func template(_ id: PlanTemplateID) -> PlanTemplate {
        all.first { $0.id == id }!
    }
}

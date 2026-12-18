import DeviceKnowledge

public enum PlanTemplateID: String, Codable, Sendable, CaseIterable, Identifiable {
    case official, initiation, firmness, antiWrinkle, ovalAndNeck, eyeContour, maintenance, coolOnly
    public var id: String { rawValue }
}

/// Calendario de 4 semanas del manual (lunes a domingo) como datos configurables.
///
/// Fuente: tabla "IMPORTANTE (4 min por función / día)" del manual de instrucciones
/// (página 8 impresa). Semanas 1 y 3: Sesión A lunes, miércoles y viernes. Semanas 2 y 4:
/// Sesión B esos mismos días. Martes, jueves, sábado y domingo: solo COOL.
/// El manual lo presenta como "un ejemplo práctico".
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

    public static let manual = OfficialCalendar(pattern: [
        .a, .cool, .a, .cool, .a, .cool, .cool,
        .b, .cool, .b, .cool, .b, .cool, .cool,
        .a, .cool, .a, .cool, .a, .cool, .cool,
        .b, .cool, .b, .cool, .b, .cool, .cool,
    ], isDraft: false)

    /// Entrada del día `index` (desde el lunes de la semana 1) con los días de tratamiento elegidos:
    /// las sesiones de cada semana pasan, en orden, a esos días, y el resto queda en COOL.
    func entry(at index: Int, sessionDays: Set<Int>?) -> Entry {
        let index = index % pattern.count
        let weekStart = index - index % 7
        let weekday = index % 7 + 1
        let week = Array(pattern[weekStart..<weekStart + 7])
        let original = week.indices.filter { week[$0] == .a || week[$0] == .b }.map { $0 + 1 }
        guard let chosen = sessionDays.map({ $0.sorted() }), chosen != original,
              chosen.count == original.count, SessionWeekdays.isValid(Set(chosen)) else {
            return pattern[index]
        }
        if let i = chosen.firstIndex(of: weekday) { return week[original[i] - 1] }
        return original.contains(weekday) ? .cool : pattern[index]
    }

    func recipe(for entry: Entry, level: Int) -> SessionRecipe? {
        switch entry {
        case .a: SessionRecipe.officialA.withLevel(level)
        case .b: SessionRecipe.officialB.withLevel(level)
        case .cool: SessionRecipe.coolOnly
        case .rest: nil
        }
    }
}

/// Lo que aporta cada función dentro de un plan. Se enseña al tocar el plan, antes de la rutina.
public struct FunctionFocus: Sendable, Hashable {
    public let function: DeviceFunction
    public let benefit: String

    public init(_ function: DeviceFunction, _ benefit: String) {
        self.function = function
        self.benefit = benefit
    }
}

/// Qué toca un día concreto en un plan con rutina semanal.
public enum PlanDay: Sendable, Hashable {
    case session(SessionRecipe)
    case cool
    case rest
}

/// Rutina fija por día de la semana (1 = lunes … 7 = domingo).
/// Los días que no aparecen son COOL o descanso según `coolOnOtherDays` de la plantilla.
public struct WeekRoutine: Sendable, Hashable {
    public let title: String?
    public let days: [Int: PlanDay]

    public init(title: String? = nil, days: [Int: PlanDay]) {
        self.title = title
        self.days = days
    }
}

public struct PlanTemplate: Sendable, Identifiable, Hashable {
    public let id: PlanTemplateID
    public let name: String
    public let summary: String
    /// Sesiones completas que se van alternando (planes sin rutina semanal fija).
    public let rotation: [SessionRecipe]
    /// Días preferidos para las sesiones completas (1 = lunes … 7 = domingo).
    public let defaultWeekdays: Set<Int>
    /// COOL en los días sin sesión completa.
    public let coolOnOtherDays: Bool
    public let defaultWeeks: Int
    /// Nivel fijo (Iniciación va siempre en nivel 1).
    public let fixedLevel: Int?
    /// Rutina día a día. Si hay más de una semana, se recorren en orden y luego se repiten.
    /// Cuando existe, manda sobre `rotation` y `defaultWeekdays`.
    public let weeklyRoutine: [WeekRoutine]
    /// Para qué sirve cada función en este plan («Prioridad»).
    public let focus: [FunctionFocus]
    /// Aviso corto, por ejemplo cuándo conviene hacerlo.
    public let note: String?
    /// Cuánto conviene mantener el plan para ver resultados, en semanas (Marketing: 8-12).
    public let recommendedWeeks: ClosedRange<Int>?

    public init(id: PlanTemplateID, name: String, summary: String,
                rotation: [SessionRecipe] = [], defaultWeekdays: Set<Int> = [1, 3, 5],
                coolOnOtherDays: Bool = true, defaultWeeks: Int = 4, fixedLevel: Int? = nil,
                weeklyRoutine: [WeekRoutine] = [], focus: [FunctionFocus] = [], note: String? = nil,
                recommendedWeeks: ClosedRange<Int>? = nil) {
        self.id = id
        self.name = name
        self.summary = summary
        self.rotation = rotation
        self.defaultWeekdays = weeklyRoutine.isEmpty
            ? defaultWeekdays
            : Set(weeklyRoutine.flatMap { $0.days.compactMap { if case .session = $0.value { $0.key } else { nil } } })
        self.coolOnOtherDays = coolOnOtherDays
        self.defaultWeeks = defaultWeeks
        self.fixedLevel = fixedLevel
        self.weeklyRoutine = weeklyRoutine
        self.focus = focus
        self.note = note
        self.recommendedWeeks = recommendedWeeks
    }

    /// Todas las sesiones completas que puede proponer el plan.
    public var allRecipes: [SessionRecipe] {
        rotation + weeklyRoutine.flatMap { week in
            week.days.sorted { $0.key < $1.key }.compactMap { if case .session(let r) = $0.value { r } else { nil } }
        }
    }

    /// Qué toca el día `weekday` de la semana `weekIndex` (contando desde 0) en un plan con rutina.
    ///
    /// `sessionDays` son los días de tratamiento que ha elegido la usuaria (por ejemplo martes,
    /// jueves y sábado). Las sesiones de la rutina pasan, en orden, a esos días; los días que
    /// la rutina tenía de sesión quedan en COOL. Si no son válidos se usa la rutina tal cual.
    public func routineDay(week weekIndex: Int, weekday: Int, sessionDays: Set<Int>? = nil) -> PlanDay? {
        guard !weeklyRoutine.isEmpty else { return nil }
        let week = weeklyRoutine[weekIndex % weeklyRoutine.count]
        let fallback: PlanDay = coolOnOtherDays ? .cool : .rest
        let original = week.days.compactMap { if case .session = $0.value { $0.key } else { nil } }.sorted()
        guard let chosen = sessionDays.map({ $0.sorted() }), chosen != original,
              chosen.count == original.count, SessionWeekdays.isValid(Set(chosen)) else {
            return week.days[weekday] ?? fallback
        }
        if let i = chosen.firstIndex(of: weekday) { return week.days[original[i]] }
        if let entry = week.days[weekday], case .session = entry { return .cool }
        return week.days[weekday] ?? fallback
    }

    // Rutinas de los planes de Cristina (Marketing), revisadas contra los límites del manual.
    // El orden de las funciones es el del botón del aparato (CLEAN, IMPORT, RF, EYE, EMS, JAW, COOL),
    // salvo en Óvalo facial, que Cristina quiere empezar por JAW. La sesión guiada sigue el orden
    // de la receta y, si la siguiente función no es la que parpadea, pide pulsar hasta que se ilumine.

    private static func s(_ id: String, _ name: String, _ f: [DeviceFunction]) -> PlanDay {
        .session(SessionRecipe(id: id, name: name, functions: f))
    }

    public static let all: [PlanTemplate] = [
        PlanTemplate(id: .official, name: "Oficial Masderm",
                     summary: "El calendario de 4 semanas del manual: Sesión A lunes, miércoles y viernes en las semanas 1 y 3, Sesión B en las semanas 2 y 4, y COOL el resto de días.",
                     rotation: [.officialA, .officialB]),
        PlanTemplate(id: .initiation, name: "Iniciación",
                     summary: "2 semanas en nivel 1 para que tu piel conozca las funciones poco a poco.",
                     defaultWeeks: 2, fixedLevel: 1,
                     weeklyRoutine: [
                        WeekRoutine(title: "Semana 1 · Adaptación", days: [
                            1: s("ini-1-lun", "Adaptación: CLEAN", [.clean, .cool]),
                            2: .cool,
                            3: s("ini-1-mie", "Adaptación: IMPORT", [.importing, .cool]),
                            4: .rest,
                            5: s("ini-1-vie", "Adaptación: RF", [.rf, .cool]),
                            6: .cool,
                            7: .rest,
                        ]),
                        WeekRoutine(title: "Semana 2 · Introducción", days: [
                            1: s("ini-2-lun", "Introducción: CLEAN y EMS", [.clean, .ems, .cool]),
                            2: .cool,
                            3: s("ini-2-mie", "Introducción: IMPORT y RF", [.importing, .rf, .cool]),
                            4: .rest,
                            5: s("ini-2-vie", "Introducción: EYE y JAW", [.eye, .jaw, .cool]),
                            6: .cool,
                            7: .rest,
                        ]),
                     ],
                     note: "Recomendado las 2 primeras semanas con el aparato."),
        PlanTemplate(id: .antiWrinkle, name: "Antiarrugas",
                     summary: "RF, IMPORT y EYE para las líneas de expresión, con EMS para tonificar.",
                     defaultWeeks: 12,
                     weeklyRoutine: [WeekRoutine(days: [
                        // Rutina confirmada por Cristina el 18-12-2026 («Actualizar plan Antiarrugas»).
                        // RF, IMPORT y EYE juntos sumarían 12 minutos de radiofrecuencia y el manual
                        // permite 8, por eso EYE nunca va con IMPORT.
                        1: s("arrugas-lun", "Antiarrugas: RF e IMPORT", [.importing, .rf, .ems, .cool]),
                        3: s("arrugas-mie", "Antiarrugas: RF y EYE", [.rf, .eye, .ems, .jaw, .cool]),
                        5: s("arrugas-vie", "Antiarrugas: RF y EYE", [.rf, .eye, .ems, .cool]),
                     ])],
                     focus: [
                        FunctionFocus(.rf, "Estimulación de colágeno y elastina."),
                        FunctionFocus(.importing, "Favorece la penetración de los activos."),
                        FunctionFocus(.eye, "Líneas del contorno de ojos."),
                        FunctionFocus(.ems, "Tonificación facial."),
                     ],
                     recommendedWeeks: 8...12),
        PlanTemplate(id: .firmness, name: "Firmeza",
                     summary: "RF y EMS en cada sesión para una piel más firme y tonificada.",
                     defaultWeeks: 12,
                     weeklyRoutine: [WeekRoutine(days: [
                        1: s("firmeza", "Firmeza", [.importing, .rf, .ems, .jaw, .cool]),
                        3: s("firmeza", "Firmeza", [.importing, .rf, .ems, .jaw, .cool]),
                        5: s("firmeza", "Firmeza", [.importing, .rf, .ems, .jaw, .cool]),
                     ])],
                     focus: [
                        FunctionFocus(.rf, "Colágeno y elastina."),
                        FunctionFocus(.ems, "Tonificación muscular."),
                        FunctionFocus(.jaw, "Trabajo de la zona mandibular."),
                        FunctionFocus(.importing, "Complemento para los activos reafirmantes."),
                     ],
                     recommendedWeeks: 8...12),
        PlanTemplate(id: .ovalAndNeck, name: "Óvalo facial",
                     summary: "JAW y EMS para definir mandíbula y papada, con RF para la firmeza.",
                     defaultWeeks: 12,
                     weeklyRoutine: [WeekRoutine(days: [
                        // Distinto de Firmeza: JAW abre la sesión e IMPORT va al final (Cristina, 18-12-2026).
                        1: s("ovalo", "Óvalo facial", [.jaw, .rf, .ems, .importing, .cool]),
                        3: s("ovalo", "Óvalo facial", [.jaw, .rf, .ems, .importing, .cool]),
                        5: s("ovalo", "Óvalo facial", [.jaw, .rf, .ems, .importing, .cool]),
                     ])],
                     focus: [
                        FunctionFocus(.jaw, "Especialmente mandíbula y papada."),
                        FunctionFocus(.ems, "Tonificación."),
                        FunctionFocus(.rf, "Firmeza de la piel."),
                        FunctionFocus(.importing, "Complemento."),
                     ],
                     recommendedWeeks: 8...12),
        PlanTemplate(id: .eyeContour, name: "Contorno de ojos",
                     summary: "Sesiones cortas centradas en el contorno de ojos.",
                     defaultWeeks: 12,
                     weeklyRoutine: [WeekRoutine(days: [
                        1: s("ojos", "Contorno de ojos", [.importing, .eye, .cool]),
                        3: s("ojos", "Contorno de ojos", [.importing, .eye, .cool]),
                        5: s("ojos", "Contorno de ojos", [.importing, .eye, .cool]),
                     ])],
                     focus: [
                        FunctionFocus(.eye, "Función específica para el contorno."),
                        FunctionFocus(.importing, "Favorece la absorción del producto."),
                        FunctionFocus(.cool, "Descongestiona y calma."),
                     ],
                     recommendedWeeks: 8...12),
        PlanTemplate(id: .maintenance, name: "Mantenimiento",
                     summary: "2 sesiones a la semana para mantener resultados.",
                     rotation: [.officialA, .officialB], defaultWeekdays: [2, 5], defaultWeeks: 8),
        PlanTemplate(id: .coolOnly, name: "Solo COOL",
                     summary: "4 minutos de frío a diario. Sin radiofrecuencia ni EMS.",
                     defaultWeekdays: []),
    ]

    public static func template(_ id: PlanTemplateID) -> PlanTemplate {
        all.first { $0.id == id }!
    }
}

/// Días de tratamiento que elige la usuaria (1 = lunes … 7 = domingo).
public enum SessionWeekdays {
    /// Los del manual y de los planes de Cristina: lunes, miércoles y viernes.
    public static let standard: Set<Int> = [1, 3, 5]

    /// Tres días sin dos seguidos, contando que el domingo va antes del lunes siguiente:
    /// así las sesiones completas siempre caen en noches alternas.
    public static func isValid(_ days: Set<Int>) -> Bool {
        guard days.count == 3, days.allSatisfy({ (1...7).contains($0) }) else { return false }
        return days.allSatisfy { !days.contains($0 % 7 + 1) }
    }

    /// Todas las combinaciones válidas, en orden: L-X-V, L-X-S, L-J-S, M-J-S, M-J-D, M-V-D, X-V-D.
    public static let allValid: [Set<Int>] = {
        var result: [Set<Int>] = []
        for a in 1...5 {
            for b in (a + 1)...6 {
                for c in (b + 1)...7 {
                    let set: Set<Int> = [a, b, c]
                    if isValid(set) { result.append(set) }
                }
            }
        }
        return result
    }()
}

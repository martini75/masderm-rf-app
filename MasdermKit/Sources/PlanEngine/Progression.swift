import DeviceKnowledge

/// Lo que la usuaria registra al terminar (en menos de 15 segundos).
public struct SessionFeedback: Codable, Sendable, Hashable {
    public var level: Int
    /// Sensación de 1 (incómoda) a 5 (muy agradable).
    public var comfort: Int
    public var redness: Bool
    public var heat: Bool
    public var itching: Bool

    public init(level: Int, comfort: Int, redness: Bool = false, heat: Bool = false, itching: Bool = false) {
        self.level = level
        self.comfort = comfort
        self.redness = redness
        self.heat = heat
        self.itching = itching
    }

    public var hasIrritation: Bool { redness || heat || itching }
}

public enum LevelSuggestion: Equatable, Sendable {
    case keep
    case suggestIncrease(to: Int)
    case suggestDecrease(to: Int)
    case suggestPause
}

/// Progresión 1 → 2 → 3 sugerida según la tolerancia registrada. Nunca automática.
public enum LevelProgression {
    /// Sesiones seguidas, cómodas y sin irritación necesarias para sugerir subir.
    public static let sessionsToSuggestIncrease = 3

    public static func suggestion(currentLevel: Int, recent: [SessionFeedback]) -> LevelSuggestion {
        guard let last = recent.last else { return .keep }
        if last.hasIrritation { return currentLevel > 1 ? .suggestDecrease(to: currentLevel - 1) : .suggestPause }
        if last.comfort <= 2 { return currentLevel > 1 ? .suggestDecrease(to: currentLevel - 1) : .keep }
        let window = recent.suffix(sessionsToSuggestIncrease)
        let ready = window.count == sessionsToSuggestIncrease
            && window.allSatisfy { $0.level == currentLevel && !$0.hasIrritation && $0.comfort >= 4 }
        if ready, currentLevel < DeviceSpec.levels.upperBound { return .suggestIncrease(to: currentLevel + 1) }
        return .keep
    }
}

/// Pausa opcional cada 3 meses coincidiendo con vacaciones (centro de ayuda de Masderm).
/// El plan la propone y la usuaria decide. Las cremas se pueden seguir usando todo el año.
public enum HolidayPause {
    public enum Season: String, Sendable { case christmas, easter, august }

    public static func season(for day: LocalDay) -> Season? {
        let parts = day.description.split(separator: "-").compactMap { Int($0) }
        let (y, m, d) = (parts[0], parts[1], parts[2])
        if (m == 12 && d >= 22) || (m == 1 && d <= 6) { return .christmas }
        if m == 8 { return .august }
        let easter = easterSunday(year: y)
        let offset = easter.days(to: day)
        if offset >= -7 && offset <= 1 { return .easter } // Domingo de Ramos a lunes de Pascua.
        return nil
    }

    /// Algoritmo de Meeus/Jones/Butcher para el domingo de Pascua (calendario gregoriano).
    public static func easterSunday(year: Int) -> LocalDay {
        let a = year % 19, b = year / 100, c = year % 100
        let d = b / 4, e = b % 4, f = (b + 8) / 25, g = (b - f + 1) / 3
        let h = (19 * a + b - d - g + 15) % 30
        let i = c / 4, k = c % 4
        let l = (32 + 2 * e + 2 * i - h - k) % 7
        let m = (a + 11 * h + 22 * l) / 451
        let month = (h + l - 7 * m + 114) / 31
        let day = ((h + l - 7 * m + 114) % 31) + 1
        return LocalDay(year: year, month: month, day: day)
    }
}

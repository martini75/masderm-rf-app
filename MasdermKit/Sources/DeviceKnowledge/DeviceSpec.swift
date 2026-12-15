// Fuente: manual oficial del RF Face Device Plus (JC-F2610) y centro de ayuda de Masderm.

/// Ficha técnica y comportamiento real del aparato.
public enum DeviceSpec {
    public static let model = "JC-F2610"
    public static let dimensionsMM = (width: 52, depth: 52, height: 175)
    public static let weightGrams = 165
    public static let input = "5 V ⎓ 1 A"
    public static let powerWatts = 8
    public static let batteryMAh = 1050
    /// Autonomía aproximada con la batería llena.
    public static let batteryLifeSeconds = 2 * 60 * 60
    public static let firstChargeSeconds = 3 * 60 * 60
    public static let levels: ClosedRange<Int> = 1...3
    public static let canBeUsedWhileCharging = false

    /// Cada función dura 4 minutos.
    public static let functionDurationSeconds = 4 * 60
    /// Pitido a mitad de función.
    public static let halfwayBeepSeconds = 2 * 60
    /// Si no se pulsa el botón para pasar a la siguiente función, se apaga en 1 minuto.
    public static let autoOffSeconds = 60
    /// La primera vez arranca en CLEAN, nivel 1.
    public static let firstBootFunction: DeviceFunction = .clean
    public static let firstBootLevel = 1
}

/// Límites de seguridad del manual. Son reglas duras: la app nunca permite saltarlas.
public enum SafetyLimits {
    public static let maxSessionSeconds = 20 * 60
    public static let maxSessionsPerDay = 1
    public static let maxRadiofrequencySeconds = 8 * 60
    public static let maxNonRadiofrequencySeconds = 8 * 60
    public static let maxCoolSeconds = 4 * 60
    /// Las sesiones con funciones distintas de COOL van en noches alternas:
    /// nunca dos días seguidos.
    public static let minDaysBetweenFullSessions = 2
    /// Unas 3 por semana. Con noches alternas nunca pueden ser más de 4 en 7 días.
    public static let maxFullSessionsPerRollingWeek = 4
    public static let recommendedFullSessionsPerWeek = 3
    /// Centro de ayuda: una misma función como máximo 2 veces seguidas (p. ej. RF + RF = 8 min).
    public static let maxConsecutiveRepeatsOfFunction = 2
    /// Centro de ayuda: tras bótox, hilos tensores u otra intervención estética,
    /// esperar al menos 1 mes antes de usar cualquier función.
    public static let monthsToWaitAfterAestheticProcedure = 1
    /// Repetir el cuestionario de contraindicaciones cada 6 meses.
    public static let contraindicationRecheckMonths = 6

    public static func maxSeconds(for group: LimitGroup) -> Int {
        switch group {
        case .radiofrequency: maxRadiofrequencySeconds
        case .nonRadiofrequency: maxNonRadiofrequencySeconds
        case .cool: maxCoolSeconds
        }
    }
}

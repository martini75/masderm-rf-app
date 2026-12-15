import DeviceKnowledge

/// El aparato no informa de su batería: la app la estima restando los minutos de uso
/// sobre las ~2 horas de autonomía del manual.
public struct BatteryEstimator: Codable, Sendable, Hashable {
    public private(set) var usedSeconds: Int = 0

    public init(usedSeconds: Int = 0) { self.usedSeconds = usedSeconds }

    public var remainingFraction: Double {
        max(0, 1 - Double(usedSeconds) / Double(DeviceSpec.batteryLifeSeconds))
    }

    public var remainingSessions: Int {
        max(0, DeviceSpec.batteryLifeSeconds - usedSeconds) / SafetyLimits.maxSessionSeconds
    }

    /// Conviene cargar si no queda batería para una sesión completa más.
    public var shouldCharge: Bool { remainingSessions < 1 }

    public mutating func register(sessionSeconds: Int) { usedSeconds += sessionSeconds }
    public mutating func registerFullCharge() { usedSeconds = 0 }
}

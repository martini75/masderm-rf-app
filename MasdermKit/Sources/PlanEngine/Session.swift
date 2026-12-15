import DeviceKnowledge

/// Un bloque de una función. El aparato siempre hace bloques de 4 minutos.
public struct SessionBlock: Hashable, Codable, Sendable {
    public var function: DeviceFunction
    /// Nivel 1–3. COOL no tiene niveles (se guarda como nil).
    public var level: Int?

    public init(_ function: DeviceFunction, level: Int? = 1) {
        self.function = function
        self.level = function.hasLevels ? (level ?? 1) : nil
    }

    public var seconds: Int { DeviceSpec.functionDurationSeconds }
}

/// Una sesión planificada: secuencia de bloques de 4 minutos.
public struct SessionRecipe: Hashable, Codable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var blocks: [SessionBlock]

    public init(id: String, name: String, blocks: [SessionBlock]) {
        self.id = id
        self.name = name
        self.blocks = blocks
    }

    public init(id: String, name: String, functions: [DeviceFunction], level: Int = 1) {
        self.init(id: id, name: name, blocks: functions.map { SessionBlock($0, level: level) })
    }

    public var totalSeconds: Int { blocks.reduce(0) { $0 + $1.seconds } }

    public func seconds(in group: LimitGroup) -> Int {
        blocks.filter { $0.function.limitGroup == group }.reduce(0) { $0 + $1.seconds }
    }

    /// ¿Incluye funciones distintas de COOL? Entonces cuenta como sesión completa (noches alternas).
    public var isFullSession: Bool { blocks.contains { $0.function != .cool } }

    public func withLevel(_ level: Int) -> SessionRecipe {
        var copy = self
        copy.blocks = blocks.map { SessionBlock($0.function, level: level) }
        return copy
    }
}

public extension SessionRecipe {
    /// Sesión A del calendario del manual.
    static let officialA = SessionRecipe(id: "A", name: "Sesión A", functions: [.rf, .eye, .ems, .jaw, .cool])
    /// Sesión B del calendario del manual.
    static let officialB = SessionRecipe(id: "B", name: "Sesión B", functions: [.clean, .importing, .ems, .jaw, .cool])
    /// Solo COOL: puede ser diario, 4 minutos.
    static let coolOnly = SessionRecipe(id: "COOL", name: "Solo COOL", functions: [.cool])
}

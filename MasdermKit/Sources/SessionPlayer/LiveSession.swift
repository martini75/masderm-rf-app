import Foundation
import DeviceKnowledge
import PlanEngine

/// Estado que pinta la Live Activity (pantalla bloqueada y Dynamic Island).
///
/// Es el `ContentState` de la Live Activity. Lleva fechas absolutas para que iOS
/// cuente los segundos solo, aunque la app esté en segundo plano.
public struct LiveSessionState: Codable, Hashable, Sendable {
    public enum Stage: String, Codable, Hashable, Sendable {
        /// Una función está en marcha.
        case running
        /// La función ha terminado: hay que pulsar el botón antes de que se apague solo.
        case awaitingButton
        /// El aparato se ha apagado solo.
        case deviceOff
        /// La usuaria ha pausado entre dos funciones.
        case paused
        case finished
    }

    public var stage: Stage
    /// Función en marcha o, si toca pulsar el botón, la siguiente.
    public var function: DeviceFunction
    public var level: Int?
    /// 0 = primera función.
    public var index: Int
    public var total: Int
    /// Inicio y fin de la cuenta atrás que se ve (la función o el minuto de apagado).
    public var countdownStart: Date
    public var countdownEnd: Date
    /// Pitido de los 2 minutos (solo con una función en marcha).
    public var halfway: Date?
    /// Texto corto de lo que hay que hacer ahora.
    public var instruction: String
    /// Al acabar hay que apagar el aparato a mano (continuación de una función cortada).
    public var turnOffAtEnd = false

    public init(stage: Stage, function: DeviceFunction, level: Int?, index: Int, total: Int,
                countdownStart: Date, countdownEnd: Date, halfway: Date?, instruction: String) {
        self.stage = stage
        self.function = function
        self.level = level
        self.index = index
        self.total = total
        self.countdownStart = countdownStart
        self.countdownEnd = countdownEnd
        self.halfway = halfway
        self.instruction = instruction
    }

    /// "Función 2 de 5".
    public var progressText: String { "Función \(index + 1) de \(total)" }
}

/// Aviso local que la app programa mientras la sesión sigue en segundo plano,
/// para no perder el pitido de los 2 minutos ni el momento de pulsar el botón.
public struct SessionAlert: Hashable, Sendable {
    public enum Kind: String, Hashable, Sendable {
        case halfway, functionFinished, deviceAutoOff, sessionFinished
    }

    public let kind: Kind
    /// Momento en segundos del reloj de la sesión (el mismo que usa `SessionPlayer`).
    public let at: Double
    public let title: String
    public let body: String

    /// Identificador para `UNUserNotificationCenter`.
    public var id: String { SessionAlert.idPrefix + kind.rawValue }
    public static let idPrefix = "session-live-"
}

public extension SessionPlayer {
    /// Estado para la Live Activity.
    /// - Parameters:
    ///   - origin: fecha real del segundo 0 del reloj de la sesión.
    ///   - speed: velocidad del reloj (1 normalmente; más en el modo demo).
    func liveState(origin: Date, speed: Double = 1) -> LiveSessionState? {
        func date(_ t: Double) -> Date { origin.addingTimeInterval(t / speed) }
        let total = recipe.blocks.count
        let function = Double(DeviceSpec.functionDurationSeconds)
        switch phase {
        case .running(let i):
            let b = recipe.blocks[i]
            var state = LiveSessionState(
                stage: .running, function: b.function, level: b.level, index: i, total: total,
                countdownStart: date(phaseStart), countdownEnd: date(phaseStart + function),
                halfway: date(phaseStart + Double(DeviceSpec.halfwayBeepSeconds)),
                instruction: mustTurnOffAfterCurrentBlock
                    ? "Apaga el aparato cuando la cuenta llegue a cero."
                    : "Desliza despacio, hacia arriba y en círculos.")
            state.turnOffAtEnd = mustTurnOffAfterCurrentBlock
            return state
        case .awaitingButton(let i):
            let b = recipe.blocks[i]
            return LiveSessionState(
                stage: .awaitingButton, function: b.function, level: b.level, index: i, total: total,
                countdownStart: date(phaseStart), countdownEnd: date(phaseStart + Double(DeviceSpec.autoOffSeconds)),
                halfway: nil,
                instruction: Self.buttonInstruction(after: recipe.blocks[i - 1].function, next: b.function))
        case .deviceOff(let i):
            let b = recipe.blocks[i]
            let t = date(phaseStart + Double(DeviceSpec.autoOffSeconds))
            return LiveSessionState(
                stage: .deviceOff, function: b.function, level: b.level, index: i, total: total,
                countdownStart: t, countdownEnd: t, halfway: nil,
                instruction: "El aparato se ha apagado solo. Enciéndelo y elige \(b.function.displayName).")
        case .paused(let i):
            let b = recipe.blocks[i]
            let t = date(phaseStart)
            return LiveSessionState(
                stage: .paused, function: b.function, level: b.level, index: i, total: total,
                countdownStart: t, countdownEnd: t, halfway: nil,
                instruction: appliedSeconds(ofBlock: i, now: phaseStart) > 0
                    ? "En pausa a mitad de \(b.function.displayName). Abre la app para seguir."
                    : "En pausa. Siguiente: \(b.function.displayName). Abre la app para seguir.")
        case .finished:
            let last = recipe.blocks.count - 1
            let b = recipe.blocks[last]
            return LiveSessionState(
                stage: .finished, function: b.function, level: b.level, index: last, total: total,
                countdownStart: origin, countdownEnd: origin, halfway: nil,
                instruction: "Sesión terminada. Registra cómo ha ido.")
        case .ready:
            return nil
        }
    }

    /// Avisos pendientes desde la fase actual hasta que la usuaria tenga que actuar.
    /// Más allá no se puede prever: la siguiente función empieza cuando pulsa el botón.
    func upcomingAlerts(after now: Double) -> [SessionAlert] {
        let function = Double(DeviceSpec.functionDurationSeconds)
        let autoOff = Double(DeviceSpec.autoOffSeconds)
        var alerts: [SessionAlert] = []
        switch phase {
        case .running(let i):
            let f = recipe.blocks[i].function
            alerts.append(SessionAlert(kind: .halfway, at: phaseStart + Double(DeviceSpec.halfwayBeepSeconds),
                                       title: "\(f.displayName): mitad", body: "Llevas 2 minutos. Quedan otros 2."))
            let end = phaseStart + function
            if i + 1 < recipe.blocks.count, mustTurnOffAfterCurrentBlock {
                alerts.append(SessionAlert(kind: .functionFinished, at: end,
                                           title: "\(f.displayName) completada: apaga el aparato",
                                           body: "Con lo de antes ya suma 4 minutos. Abre la app para seguir con \(recipe.blocks[i + 1].function.displayName)."))
            } else if i + 1 < recipe.blocks.count {
                let next = recipe.blocks[i + 1].function
                alerts.append(SessionAlert(kind: .functionFinished, at: end,
                                           title: "\(f.displayName) terminada",
                                           body: Self.buttonInstruction(after: f, next: next)))
                alerts.append(autoOffAlert(at: end + autoOff, next: next))
            } else {
                alerts.append(SessionAlert(kind: .sessionFinished, at: end, title: "Sesión terminada",
                                           body: "Apaga el aparato y registra cómo ha ido en 15 segundos."))
            }
        case .awaitingButton(let i):
            alerts.append(autoOffAlert(at: phaseStart + autoOff, next: recipe.blocks[i].function))
        default:
            break
        }
        return alerts.filter { $0.at > now }
    }

    private func autoOffAlert(at t: Double, next: DeviceFunction) -> SessionAlert {
        SessionAlert(kind: .deviceAutoOff, at: t, title: "El aparato se ha apagado",
                     body: "Ha pasado 1 minuto sin pulsar. Enciéndelo y elige \(next.displayName) para seguir.")
    }
}

import DeviceKnowledge
import PlanEngine

/// Eventos que la UI traduce en háptica, sonido, notificaciones y Live Activity.
public enum PlayerEvent: Equatable, Sendable {
    case functionStarted(DeviceFunction, index: Int)
    /// Igual que el pitido del aparato a los 2 minutos.
    case halfwayBeep(DeviceFunction)
    /// La función ha terminado: en el aparato parpadea la siguiente y hay que pulsar el botón.
    case functionFinished(DeviceFunction, next: DeviceFunction)
    /// Han pasado 60 s sin pulsar: el aparato se ha apagado solo.
    case deviceAutoOff
    /// La usuaria ha pausado entre dos funciones (le han interrumpido). `next` es la que toca al seguir.
    case paused(next: DeviceFunction)
    case sessionFinished
}

public enum PlayerPhase: Equatable, Sendable {
    case ready
    case running(index: Int)
    case awaitingButton(nextIndex: Int)
    case deviceOff(resumeIndex: Int)
    /// Pausa entre funciones: al seguir empieza la función `nextIndex`.
    case paused(nextIndex: Int)
    case finished
}

/// Temporizador fiel al aparato: bloques de 4 min, aviso a los 2 min y minuto de apagado automático.
///
/// Trabaja con marcas de tiempo absolutas (segundos), así no se desincroniza si la app pasa a
/// segundo plano: basta con llamar a `update(now:)` al volver.
public struct SessionPlayer: Sendable {
    public let recipe: SessionRecipe
    public private(set) var phase: PlayerPhase = .ready
    /// Momento (en segundos del reloj de la sesión) en que empezó la fase actual.
    public private(set) var phaseStart: Double = 0
    private var beepSent = false

    public init(recipe: SessionRecipe) {
        precondition(RuleValidator.validate(recipe).isEmpty, "No se puede reproducir una sesión que rompe el manual")
        self.recipe = recipe
    }

    public var currentBlock: SessionBlock? {
        switch phase {
        case .running(let i): recipe.blocks[i]
        case .awaitingButton(let i), .deviceOff(let i), .paused(let i): recipe.blocks[i]
        default: nil
        }
    }

    /// La usuaria pulsa "Empezar" a la vez que enciende el aparato.
    public mutating func start(at now: Double) -> [PlayerEvent] {
        guard phase == .ready, let first = recipe.blocks.first else { return [] }
        return begin(index: 0, function: first.function, at: now)
    }

    /// La usuaria ha pulsado el botón del aparato para activar la siguiente función
    /// (o lo ha vuelto a encender tras el apagado automático).
    public mutating func confirmNextFunction(at now: Double) -> [PlayerEvent] {
        switch phase {
        case .awaitingButton(let i), .deviceOff(let i):
            return begin(index: i, function: recipe.blocks[i].function, at: now)
        default:
            return []
        }
    }

    public mutating func stop() { phase = .finished }

    /// Pausa entre dos funciones. El aparato no tiene pausa: con una función en marcha no se
    /// puede parar, así que solo se pausa cuando ha terminado una y aún no se ha pulsado el botón
    /// (o cuando el aparato ya se ha apagado solo). La usuaria lo apaga y no corre ningún reloj.
    public mutating func pause(at now: Double) -> [PlayerEvent] {
        switch phase {
        case .awaitingButton(let i), .deviceOff(let i):
            phase = .paused(nextIndex: i)
            phaseStart = now
            return [.paused(next: recipe.blocks[i].function)]
        default:
            return []
        }
    }

    /// Sigue tras la pausa: la usuaria ha encendido el aparato en la siguiente función.
    public mutating func resume(at now: Double) -> [PlayerEvent] {
        guard case .paused(let i) = phase else { return [] }
        return begin(index: i, function: recipe.blocks[i].function, at: now)
    }

    /// Avanza el reloj. Devuelve los eventos ocurridos desde la última llamada.
    public mutating func update(now: Double) -> [PlayerEvent] {
        var events: [PlayerEvent] = []
        switch phase {
        case .running(let i):
            let elapsed = now - phaseStart
            let block = recipe.blocks[i]
            if !beepSent, elapsed >= Double(DeviceSpec.halfwayBeepSeconds) {
                beepSent = true
                events.append(.halfwayBeep(block.function))
            }
            if elapsed >= Double(DeviceSpec.functionDurationSeconds) {
                let finishedAt = phaseStart + Double(DeviceSpec.functionDurationSeconds)
                if i + 1 < recipe.blocks.count {
                    let next = recipe.blocks[i + 1].function
                    events.append(.functionFinished(block.function, next: next))
                    phase = .awaitingButton(nextIndex: i + 1)
                    phaseStart = finishedAt
                    events += update(now: now)
                } else {
                    phase = .finished
                    events.append(.sessionFinished)
                }
            }
        case .awaitingButton(let i):
            if now - phaseStart >= Double(DeviceSpec.autoOffSeconds) {
                phase = .deviceOff(resumeIndex: i)
                events.append(.deviceAutoOff)
            }
        default:
            break
        }
        return events
    }

    /// Segundos restantes de la función actual (o del minuto de apagado automático).
    public func remaining(now: Double) -> Double {
        switch phase {
        case .running: max(0, Double(DeviceSpec.functionDurationSeconds) - (now - phaseStart))
        case .awaitingButton: max(0, Double(DeviceSpec.autoOffSeconds) - (now - phaseStart))
        default: 0
        }
    }

    /// Progreso 0…1 de la función actual, para el anillo coral.
    public func progress(now: Double) -> Double {
        guard case .running = phase else { return phase == .finished ? 1 : 0 }
        return min(1, (now - phaseStart) / Double(DeviceSpec.functionDurationSeconds))
    }

    /// Instrucción para pasar a la siguiente función en el aparato.
    public static func buttonInstruction(after finished: DeviceFunction, next: DeviceFunction) -> String {
        if finished.next == next {
            "Pulsa el botón para activar \(next.displayName), que está parpadeando."
        } else {
            "Pulsa el botón de encendido hasta que se ilumine \(next.displayName)."
        }
    }

    private mutating func begin(index: Int, function: DeviceFunction, at now: Double) -> [PlayerEvent] {
        phase = .running(index: index)
        phaseStart = now
        beepSent = false
        return [.functionStarted(function, index: index)]
    }
}

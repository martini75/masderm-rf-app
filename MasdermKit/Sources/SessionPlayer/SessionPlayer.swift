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

public enum PlayerPhase: Equatable, Codable, Sendable {
    case ready
    case running(index: Int)
    case awaitingButton(nextIndex: Int)
    case deviceOff(resumeIndex: Int)
    /// En pausa, sin reloj: al seguir empieza la función `nextIndex`, o continúa si se quedó a medias.
    case paused(nextIndex: Int)
    case finished
}

/// Temporizador fiel al aparato: bloques de 4 min, aviso a los 2 min y minuto de apagado automático.
///
/// Trabaja con marcas de tiempo absolutas (segundos), así no se desincroniza si la app pasa a
/// segundo plano: basta con llamar a `update(now:)` al volver.
public struct SessionPlayer: Codable, Equatable, Sendable {
    public let recipe: SessionRecipe
    public private(set) var phase: PlayerPhase = .ready
    /// Momento (en segundos del reloj de la sesión) en que empezó la fase actual.
    /// Al retomar una función a medias va adelantado lo ya aplicado, para que cuente solo lo que falta.
    public private(set) var phaseStart: Double = 0
    private var beepSent = false
    /// Segundos aplicados de cada bloque (sin contar el que esté en marcha).
    private var applied: [Double]
    /// El bloque en marcha es la continuación de uno que se cortó: el aparato contará otros
    /// 4 minutos, así que hay que apagarlo a mano cuando se complete lo que faltaba.
    private var isContinuation = false

    public init(recipe: SessionRecipe) {
        precondition(RuleValidator.validate(recipe).isEmpty, "No se puede reproducir una sesión que rompe el manual")
        self.recipe = recipe
        applied = Array(repeating: 0, count: recipe.blocks.count)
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

    /// La usuaria da la sesión por terminada antes del final. Lo aplicado se conserva.
    public mutating func finish(at now: Double) {
        _ = interrupt(at: now)
        phase = .finished
    }

    /// El aparato se ha apagado (o hay que cortar) a mitad de una función: la app no puede
    /// saberlo sola porque el aparato no se comunica con ella. Guarda lo aplicado hasta `now`.
    public mutating func interrupt(at now: Double) -> [PlayerEvent] {
        let events = update(now: now)
        guard case .running(let i) = phase else { return events + pause(at: now) }
        applied[i] = max(0, now - phaseStart)
        phase = .paused(nextIndex: i)
        phaseStart = now
        return events + [.paused(next: recipe.blocks[i].function)]
    }

    /// Segundos aplicados del bloque `index`, incluido el que esté en marcha.
    public func appliedSeconds(ofBlock index: Int, now: Double) -> Int {
        var seconds = applied[index]
        if case .running(index) = phase { seconds = now - phaseStart }
        return Int(min(max(0, seconds), Double(DeviceSpec.functionDurationSeconds)).rounded(.up))
    }

    /// Lo que se ha aplicado de verdad: bloques empezados, en orden, con sus segundos.
    public func appliedBlocks(now: Double) -> [AppliedBlock] {
        recipe.blocks.indices.compactMap { i in
            let seconds = appliedSeconds(ofBlock: i, now: now)
            return seconds > 0 ? AppliedBlock(function: recipe.blocks[i].function, seconds: seconds) : nil
        }
    }

    /// Pausa entre dos funciones. El aparato no tiene pausa: con una función en marcha no se
    /// puede parar (si se corta, es `interrupt`), así que solo se pausa cuando ha terminado una y aún no se ha pulsado el botón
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

    /// Sigue tras la pausa: la usuaria ha encendido el aparato en la función que toca.
    /// Si esa función se quedó a medias, solo corre el tiempo que faltaba.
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
                applied[i] = Double(DeviceSpec.functionDurationSeconds)
                if i + 1 < recipe.blocks.count {
                    let next = recipe.blocks[i + 1].function
                    events.append(.functionFinished(block.function, next: next))
                    // Tras una continuación el aparato sigue en marcha: hay que apagarlo, sin minuto de espera.
                    phase = isContinuation ? .paused(nextIndex: i + 1) : .awaitingButton(nextIndex: i + 1)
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

    /// ¿Hay que apagar el aparato a mano al acabar la función en marcha?
    public var mustTurnOffAfterCurrentBlock: Bool {
        if case .running = phase { isContinuation } else { false }
    }

    /// Segundos restantes de la función actual (o del minuto de apagado automático).
    public func remaining(now: Double) -> Double {
        switch phase {
        case .running: max(0, Double(DeviceSpec.functionDurationSeconds) - (now - phaseStart))
        case .awaitingButton: max(0, Double(DeviceSpec.autoOffSeconds) - (now - phaseStart))
        case .paused(let i): Double(DeviceSpec.functionDurationSeconds) - applied[i]
        default: 0
        }
    }

    /// Progreso 0…1 de la función actual, para el anillo coral.
    public func progress(now: Double) -> Double {
        if case .paused(let i) = phase { return applied[i] / Double(DeviceSpec.functionDurationSeconds) }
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
        phaseStart = now - applied[index]
        isContinuation = applied[index] > 0
        beepSent = applied[index] >= Double(DeviceSpec.halfwayBeepSeconds)
        return [.functionStarted(function, index: index)]
    }
}

/// Tiempo aplicado de verdad de una función.
public struct AppliedBlock: Hashable, Sendable {
    public var function: DeviceFunction
    public var seconds: Int

    public init(function: DeviceFunction, seconds: Int) {
        self.function = function
        self.seconds = seconds
    }
}

import Testing
@testable import SessionPlayer
import PlanEngine
import DeviceKnowledge

@Suite("Temporizador fiel al aparato")
struct SessionPlayerTests {
    @Test func flujoCompletoDeLaSesionA() {
        var p = SessionPlayer(recipe: .officialA)
        #expect(p.start(at: 0) == [.functionStarted(.rf, index: 0)])
        #expect(p.update(now: 119).isEmpty)
        #expect(p.update(now: 120) == [.halfwayBeep(.rf)])
        #expect(p.update(now: 200).isEmpty)
        #expect(p.update(now: 240) == [.functionFinished(.rf, next: .eye)])
        #expect(p.phase == .awaitingButton(nextIndex: 1))
        #expect(p.remaining(now: 250) == 50)
        #expect(p.confirmNextFunction(at: 250) == [.functionStarted(.eye, index: 1)])
        #expect(p.update(now: 250 + 240) == [.halfwayBeep(.eye), .functionFinished(.eye, next: .ems)])
    }

    @Test func seApagaSolaSiNoSePulsaEnUnMinuto() {
        var p = SessionPlayer(recipe: .officialB)
        _ = p.start(at: 0)
        _ = p.update(now: 240)
        #expect(p.update(now: 299).isEmpty)
        #expect(p.update(now: 300) == [.deviceAutoOff])
        #expect(p.phase == .deviceOff(resumeIndex: 1))
        #expect(p.confirmNextFunction(at: 400) == [.functionStarted(.importing, index: 1)])
    }

    @Test func vueltaDeSegundoPlanoProcesaTodoLoPendiente() {
        var p = SessionPlayer(recipe: .officialA)
        _ = p.start(at: 0)
        #expect(p.update(now: 1000) == [.halfwayBeep(.rf), .functionFinished(.rf, next: .eye), .deviceAutoOff])
    }

    @Test func terminaTrasLaUltimaFuncion() {
        var p = SessionPlayer(recipe: .coolOnly)
        _ = p.start(at: 0)
        #expect(p.update(now: 240) == [.halfwayBeep(.cool), .sessionFinished])
        #expect(p.phase == .finished)
    }

    @Test func pausaYSigueContandoSoloLoQueFaltaba() {
        var p = SessionPlayer(recipe: .officialA)
        _ = p.start(at: 0)
        _ = p.update(now: 150) // pasado el pitido
        #expect(p.pause(at: 150) == [.paused(.rf)])
        #expect(p.phase == .paused(index: 0, elapsed: 150))
        // En pausa el tiempo no corre ni se apaga nada.
        #expect(p.update(now: 2000).isEmpty)
        #expect(p.remaining(now: 2000) == 90)
        #expect(p.currentBlock?.function == .rf)
        #expect(p.upcomingAlerts(after: 2000).isEmpty)
        #expect(p.liveState(origin: .now)?.stage == .paused)
        #expect(p.resume(at: 2000) == [.resumed(.rf, index: 0)])
        #expect(p.remaining(now: 2000) == 90)
        // El pitido de la mitad ya sonó antes de la pausa: no se repite.
        #expect(p.update(now: 2089).isEmpty)
        #expect(p.update(now: 2090) == [.functionFinished(.rf, next: .eye)])
    }

    @Test func soloSePausaUnaFuncionEnMarcha() {
        var p = SessionPlayer(recipe: .officialA)
        #expect(p.pause(at: 0).isEmpty)
        _ = p.start(at: 0)
        _ = p.update(now: 240)
        #expect(p.pause(at: 245).isEmpty, "esperando el botón no hay nada que pausar")
        #expect(p.resume(at: 250).isEmpty)
    }

    @Test func instruccionesDelBoton() {
        #expect(SessionPlayer.buttonInstruction(after: .rf, next: .eye).contains("parpadeando"))
        #expect(SessionPlayer.buttonInstruction(after: .rf, next: .rf).contains("hasta que se ilumine RF"))
    }

    @Test func bateriaEstimada() {
        var b = BatteryEstimator()
        #expect(b.remainingSessions == 6)
        for _ in 0..<6 { b.register(sessionSeconds: 20 * 60) }
        #expect(b.shouldCharge)
        b.registerFullCharge()
        #expect(b.remainingFraction == 1)
    }
}

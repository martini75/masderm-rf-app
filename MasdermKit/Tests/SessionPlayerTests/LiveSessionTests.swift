import Foundation
import Testing
@testable import SessionPlayer
import PlanEngine
import DeviceKnowledge

@Suite("Live Activity y avisos en segundo plano")
struct LiveSessionTests {
    let origin = Date(timeIntervalSince1970: 1_000_000)

    @Test func antesDeEmpezarNoHayLiveActivity() {
        let p = SessionPlayer(recipe: .officialA)
        #expect(p.liveState(origin: origin) == nil)
        #expect(p.upcomingAlerts(after: 0).isEmpty)
    }

    @Test func funcionEnMarchaCuentaCuatroMinutosConPitidoALos2() throws {
        var p = SessionPlayer(recipe: .officialA)
        _ = p.start(at: 0)
        let s = try #require(p.liveState(origin: origin))
        #expect(s.stage == .running)
        #expect(s.function == .rf)
        #expect(s.progressText == "Función 1 de 5")
        #expect(s.countdownEnd.timeIntervalSince(s.countdownStart) == 240)
        #expect(s.halfway == origin.addingTimeInterval(120))
    }

    @Test func esperandoBotonCuentaElMinutoDeApagado() throws {
        var p = SessionPlayer(recipe: .officialA)
        _ = p.start(at: 0)
        _ = p.update(now: 240)
        let s = try #require(p.liveState(origin: origin))
        #expect(s.stage == .awaitingButton)
        #expect(s.function == .eye)
        #expect(s.countdownStart == origin.addingTimeInterval(240))
        #expect(s.countdownEnd == origin.addingTimeInterval(300))
        #expect(s.instruction.contains("EYE"))
    }

    @Test func modoDemoComprimeElTiempo() throws {
        var p = SessionPlayer(recipe: .officialA)
        _ = p.start(at: 0)
        let s = try #require(p.liveState(origin: origin, speed: 20))
        #expect(s.countdownEnd == origin.addingTimeInterval(12))
    }

    @Test func avisosDeUnaFuncionIntermedia() {
        var p = SessionPlayer(recipe: .officialA)
        _ = p.start(at: 0)
        let a = p.upcomingAlerts(after: 0)
        #expect(a.map(\.kind) == [.halfway, .functionFinished, .deviceAutoOff])
        #expect(a.map(\.at) == [120, 240, 300])
        #expect(a[1].body == SessionPlayer.buttonInstruction(after: .rf, next: .eye))
        // Pasado el pitido, ya no se vuelve a avisar.
        #expect(p.upcomingAlerts(after: 150).map(\.kind) == [.functionFinished, .deviceAutoOff])
    }

    @Test func ultimaFuncionAvisaDelFinal() {
        var p = SessionPlayer(recipe: .coolOnly)
        _ = p.start(at: 0)
        #expect(p.upcomingAlerts(after: 0).map(\.kind) == [.halfway, .sessionFinished])
    }

    @Test func esperandoBotonSoloQuedaElApagado() {
        var p = SessionPlayer(recipe: .officialB)
        _ = p.start(at: 0)
        _ = p.update(now: 240)
        #expect(p.upcomingAlerts(after: 250).map(\.kind) == [.deviceAutoOff])
        _ = p.update(now: 300)
        #expect(p.upcomingAlerts(after: 300).isEmpty)
        #expect(p.liveState(origin: origin)?.stage == .deviceOff)
    }

    @Test func elEstadoSeCodificaParaActivityKit() throws {
        var p = SessionPlayer(recipe: .officialA)
        _ = p.start(at: 0)
        let s = try #require(p.liveState(origin: origin))
        let back = try JSONDecoder().decode(LiveSessionState.self, from: JSONEncoder().encode(s))
        #expect(back == s)
    }
}

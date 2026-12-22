import Foundation
import Testing
@testable import SessionPlayer
import PlanEngine
import DeviceKnowledge

@Suite("Sesiones interrumpidas")
struct InterruptedSessionTests {
    /// Todas las funciones completas salvo la última, que se corta a los `cut` segundos.
    func almostDone(cut: Double) -> (SessionPlayer, Double) {
        var p = SessionPlayer(recipe: .officialA)
        _ = p.start(at: 0)
        for i in 1..<5 {
            _ = p.update(now: Double(i) * 240)
            _ = p.confirmNextFunction(at: Double(i) * 240)
        }
        let now = 960 + cut
        #expect(p.interrupt(at: now).last == .paused(next: .cool))
        return (p, now)
    }

    @Test func apagadoAlFinalDeLaUltimaFuncionConservaTodo() {
        var (p, now) = almostDone(cut: 200)
        #expect(p.appliedBlocks(now: now + 5000).map(\.seconds) == [240, 240, 240, 240, 200])
        #expect(p.remaining(now: now + 5000) == 40)
        p.finish(at: now + 5000)
        #expect(p.phase == .finished)
        #expect(p.appliedBlocks(now: now + 9000).map(\.seconds) == [240, 240, 240, 240, 200])
    }

    @Test func alSeguirSoloCorreLoQueFaltaba() {
        var (p, now) = almostDone(cut: 200)
        _ = p.resume(at: now + 600)
        #expect(p.remaining(now: now + 600) == 40)
        #expect(p.update(now: now + 639).isEmpty)
        #expect(p.update(now: now + 640) == [.sessionFinished])
        #expect(p.appliedBlocks(now: now + 640).reduce(0) { $0 + $1.seconds } == 1200)
    }

    @Test func variosCortesNuncaPasanDelLimiteDeRadiofrecuencia() {
        var p = SessionPlayer(recipe: .officialA)
        _ = p.start(at: 0)
        var now = 0.0
        while p.phase != .finished {
            now += 70
            _ = p.interrupt(at: now)
            now += 30
            if case .paused = p.phase { _ = p.resume(at: now) }
        }
        let rf = p.appliedBlocks(now: now).filter { $0.function.usesRadiofrequency }.reduce(0) { $0 + $1.seconds }
        #expect(rf == SafetyLimits.maxRadiofrequencySeconds)
    }

    /// Al volver a encenderlo, el aparato cuenta otros 4 minutos: hay que apagarlo antes.
    @Test func trasUnaContinuacionHayQueApagarElAparato() {
        var p = SessionPlayer(recipe: .officialA)
        _ = p.start(at: 0)
        _ = p.interrupt(at: 180)
        _ = p.resume(at: 300)
        #expect(p.mustTurnOffAfterCurrentBlock)
        let alerts = p.upcomingAlerts(after: 300)
        #expect(alerts.map(\.kind) == [.functionFinished])
        #expect(alerts[0].at == 360)
        #expect(alerts[0].title.contains("apaga"))
        #expect(p.update(now: 360) == [.functionFinished(.rf, next: .eye)])
        #expect(p.phase == .paused(nextIndex: 1))
        #expect(p.remaining(now: 400) == 240)
        _ = p.resume(at: 400)
        #expect(!p.mustTurnOffAfterCurrentBlock)
    }

    @Test func terminarAMediasConLaFuncionEnMarcha() {
        var p = SessionPlayer(recipe: .officialA)
        _ = p.start(at: 0)
        p.finish(at: 90)
        #expect(p.appliedBlocks(now: 500) == [AppliedBlock(function: .rf, seconds: 90)])
    }

    // MARK: Guardado

    var madrid: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Madrid")!
        return c
    }
    func date(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        madrid.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }

    @Test func seGuardaYSeRecuperaIgual() throws {
        let (p, _) = almostDone(cut: 100)
        let s = SessionSnapshot(startedAt: date(22, 1), planDay: LocalDay(year: 2026, month: 12, day: 21), player: p)
        #expect(try JSONDecoder().decode(SessionSnapshot.self, from: JSONEncoder().encode(s)) == s)
    }

    @Test func siLaAppSeCierraLaFuncionEnMarchaCuentaEntera() {
        var p = SessionPlayer(recipe: .officialA)
        _ = p.start(at: 0)
        let s = SessionSnapshot(startedAt: date(21, 22), planDay: nil, player: p)
        #expect(s.appliedBlocks(at: date(21, 22, 2)).map(\.seconds) == [120])
        #expect(s.appliedBlocks(at: date(21, 23)).map(\.seconds) == [240])
        #expect(s.updated(at: date(21, 23)).player.phase == .deviceOff(resumeIndex: 1))
    }

    @Test func soloSeRetomaLaMismaNoche() {
        let p = SessionPlayer(recipe: .officialA)
        let noche = SessionSnapshot(startedAt: date(21, 21), planDay: nil, player: p)
        #expect(noche.canResume(at: date(22, 3, 59), calendar: madrid))
        #expect(!noche.canResume(at: date(22, 4), calendar: madrid))
        let tarde = SessionSnapshot(startedAt: date(22, 3, 50), planDay: nil, player: p)
        #expect(tarde.canResume(at: date(22, 4, 10), calendar: madrid))
        #expect(!tarde.canResume(at: date(22, 21), calendar: madrid))
    }

    @Test func aMediasCuentaParaElDescanso() {
        var p = SessionPlayer(recipe: .officialA)
        _ = p.start(at: 0)
        _ = p.interrupt(at: 60)
        let hecha = SessionSnapshot(startedAt: date(22, 1), planDay: nil, player: p)
            .performed(at: date(22, 9), calendar: madrid)
        let lunes = LocalDay(year: 2026, month: 12, day: 21)
        #expect(hecha == PerformedSession(night: lunes, isFullSession: true))
        #expect(RuleValidator.blocksPerforming(.officialA, on: lunes.adding(days: 1), performed: [hecha]) != nil)
        #expect(RuleValidator.blocksPerforming(.officialA, on: lunes.adding(days: 2), performed: [hecha]) == nil)
    }
}

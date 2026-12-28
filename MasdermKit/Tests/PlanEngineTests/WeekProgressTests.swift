import Testing
@testable import PlanEngine

@Suite("Anillo de la semana")
struct WeekProgressTests {
    let lunes = LocalDay(year: 2026, month: 12, day: 21)
    private func noche(_ offset: Int) -> LocalDay { lunes.adding(days: offset) }
    private func plan(_ id: PlanTemplateID = .official, start: Int = 0) -> Plan {
        PlanEngine.generate(PlanRequest(template: id, start: noche(start), weekdays: [1, 3, 5]))
    }
    private func hechas(_ offsets: Int...) -> [PerformedSession] {
        offsets.map { PerformedSession(night: noche($0), isFullSession: true) }
    }

    @Test func tresSesionesCierranLaSemana() {
        let p = plan()
        let cero = WeekProgress(plan: p, performed: [], tonight: lunes)
        #expect(cero.done == 0 && cero.target == 3 && cero.next == lunes)
        let una = WeekProgress(plan: p, performed: hechas(0), tonight: lunes)
        #expect(una.done == 1 && una.target == 3 && una.next == noche(2) && !una.isComplete)
        let tres = WeekProgress(plan: p, performed: hechas(0, 2, 4), tonight: noche(5))
        #expect(tres.isComplete && tres.target == 3 && tres.next == noche(7))
    }

    @Test func elLunesEmpiezaDeCero() {
        let w = WeekProgress(plan: plan(), performed: hechas(0, 2, 4), tonight: noche(7))
        #expect(w.done == 0 && w.target == 3)
    }

    @Test func elCoolNoLlenaElAnilloDeUnPlanDeTratamiento() {
        let cool = [PerformedSession(night: noche(1), isFullSession: false)]
        #expect(WeekProgress(plan: plan(), performed: cool, tonight: noche(1)).done == 0)
    }

    @Test func unaSesionPerdidaOAplazadaDejaElAnilloAbierto() throws {
        #expect(WeekProgress(plan: plan(), performed: hechas(0, 2), tonight: noche(6)).target == 3)
        let aplazada = try #require(PlanEngine.postpone(noche(4), to: noche(7), in: plan()))
        let w = WeekProgress(plan: aplazada, performed: hechas(0, 2), tonight: noche(5))
        #expect(w.done == 2 && w.target == 3)
    }

    @Test func nuncaPideMasDe3() throws {
        let movida = try #require(PlanEngine.postpone(lunes, to: noche(1), in: plan()))
        #expect(WeekProgress(plan: movida, performed: [], tonight: noche(1)).target == 3)
    }

    @Test func laPrimeraSemanaYLaPausaPidenSoloLoQueToca() {
        #expect(WeekProgress(plan: plan(start: 3), performed: [], tonight: noche(3)).target == 1)
        #expect(WeekProgress(plan: plan(start: 5), performed: [], tonight: noche(5)).target == 0)
        let pausa = PlanEngine.pauseForIrritation(from: noche(1), days: 6, in: plan())
        #expect(WeekProgress(plan: pausa, performed: hechas(0), tonight: noche(1)).isComplete)
    }

    @Test func cambiarDePlanNoVaciaLaSemana() {
        let w = WeekProgress(plan: plan(.firmness, start: 3), performed: hechas(0, 2), tonight: noche(3))
        #expect(w.done == 2 && w.target == 3)
    }

    @Test func soloCoolCuentaLasSieteNoches() {
        let cool = [0, 1].map { PerformedSession(night: noche($0), isFullSession: false) }
        let w = WeekProgress(plan: plan(.coolOnly), performed: cool, tonight: noche(1))
        #expect(w.done == 2 && w.target == 7 && w.countsCool && w.next == noche(2))
    }
}

import Foundation
import Testing
@testable import PlanEngine
import DeviceKnowledge

@Suite("Margen de madrugada y sesiones anteriores")
struct CatchUpTests {
    let lunes = LocalDay(year: 2026, month: 12, day: 21)
    var martes: LocalDay { lunes.adding(days: 1) }
    var miercoles: LocalDay { lunes.adding(days: 2) }
    var madrid: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Madrid")!
        return c
    }
    var plan: Plan { PlanEngine.generate(PlanRequest(template: .official, start: lunes)) }

    func night(_ hour: Int, _ minute: Int) -> LocalDay {
        let d = madrid.date(from: DateComponents(year: 2026, month: 12, day: 22, hour: hour, minute: minute))!
        return .night(of: d, calendar: madrid)
    }

    @Test func hastaLasCuatroCuentaLaNocheAnterior() {
        #expect(night(0, 0) == lunes)
        #expect(night(3, 59) == lunes)
        #expect(night(4, 0) == martes)
        #expect(night(23, 59) == martes)
    }

    @Test func hacerlaEnSuNocheNoMueveNada() {
        var esperado = plan
        esperado.sessions[0].status = .done
        #expect(PlanEngine.complete(lunes, on: lunes, in: plan) == esperado)
    }

    @Test func recuperarElMartesDejaElMiercolesEnCoolYCorreElResto() {
        let after = PlanEngine.complete(lunes, on: martes, in: plan)
        #expect(after.session(on: lunes)?.status == .done)
        #expect(after.session(on: martes)?.status == .skipped)
        #expect(after.session(on: miercoles)?.recipe == .coolOnly)
        #expect(after.session(on: miercoles)?.status == .planned)
        #expect(after.session(on: lunes.adding(days: 4))?.recipe == plan.session(on: miercoles)?.recipe)
        #expect(RuleValidator.validate(schedule: after.sessions).isEmpty)
    }

    @Test func recuperarEnUnaNocheDeSesionCorreLaDeEsaNoche() {
        let after = PlanEngine.complete(lunes, on: miercoles, in: plan)
        #expect(after.session(on: lunes)?.status == .done)
        #expect(after.session(on: miercoles)?.status == .skipped)
        #expect(after.session(on: lunes.adding(days: 4))?.recipe == plan.session(on: miercoles)?.recipe)
        #expect(RuleValidator.validate(schedule: after.sessions).isEmpty)
    }

    /// Recuperar cualquier sesión cualquier noche posterior nunca deja dos noches seguidas de verdad.
    @Test func elPlanRestanteRespetaElDescansoReal() {
        for template in PlanTemplate.all {
            let p = PlanEngine.generate(PlanRequest(template: template.id, start: lunes))
            for s in p.sessions.prefix(14) where s.recipe.isFullSession {
                for delay in 1...7 {
                    let noche = s.day.adding(days: delay)
                    let after = PlanEngine.complete(s.day, on: noche, in: p)
                    let hecha = PerformedSession(night: noche, isFullSession: true)
                    #expect(RuleValidator.validate(schedule: after.sessions).isEmpty)
                    for next in after.sessions where next.day > noche && next.day.days(to: noche) >= -2 && next.status == .planned {
                        #expect(RuleValidator.blocksPerforming(next.recipe, on: next.day, performed: [hecha]) == nil)
                    }
                }
            }
        }
    }

    @Test func noDejaRecuperarSinDescanso() {
        let a = SessionRecipe.officialA
        let ayer = [PerformedSession(night: lunes, isFullSession: true)]
        #expect(RuleValidator.blocksPerforming(a, on: martes, performed: ayer) == .fullSessionsOnConsecutiveDays(lunes, martes))
        #expect(RuleValidator.blocksPerforming(a, on: miercoles, performed: ayer) == nil)
        #expect(RuleValidator.blocksPerforming(.coolOnly, on: martes, performed: ayer) == nil)
        #expect(RuleValidator.blocksPerforming(.coolOnly, on: lunes, performed: ayer) == .moreThanOneSessionPerDay(lunes))
        #expect(RuleValidator.blocksPerforming(a, on: martes, performed: [],
                                               eligibility: .init(contraindications: [.systemicDisease])) == .blockedByContraindication)
    }

    @Test func sesionesPendientesSoloCompletasYRecientes() {
        var p = PlanEngine.skip(lunes, in: plan)
        #expect(PlanEngine.missedSessions(in: p, before: miercoles).isEmpty)
        p = plan
        #expect(PlanEngine.missedSessions(in: p, before: lunes).isEmpty)
        #expect(PlanEngine.missedSessions(in: p, before: lunes.adding(days: 3)).map(\.day) == [miercoles, lunes])
        #expect(PlanEngine.missedSessions(in: p, before: lunes.adding(days: 8)).map(\.day) == [lunes.adding(days: 7), lunes.adding(days: 4), miercoles])
    }
}

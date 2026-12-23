import Foundation
import Testing
@testable import PlanEngine
import DeviceKnowledge

@Suite("Posponer la sesión")
struct PostponeTests {
    let lunes = LocalDay(year: 2026, month: 12, day: 21)
    var martes: LocalDay { lunes.adding(days: 1) }
    var miercoles: LocalDay { lunes.adding(days: 2) }
    var jueves: LocalDay { lunes.adding(days: 3) }
    var viernes: LocalDay { lunes.adding(days: 4) }
    var plan: Plan { PlanEngine.generate(PlanRequest(template: .official, start: lunes)) }

    @Test func aMananaCorreLaQueQuedaPegada() throws {
        let after = try #require(PlanEngine.postpone(lunes, to: martes, in: plan))
        #expect(after.session(on: lunes)?.status == .skipped)
        #expect(after.session(on: martes)?.recipe == plan.session(on: lunes)?.recipe)
        #expect(after.session(on: martes)?.status == .planned)
        #expect(after.session(on: miercoles)?.recipe == .coolOnly)
        #expect(after.session(on: viernes)?.recipe == plan.session(on: miercoles)?.recipe)
        #expect(RuleValidator.validate(schedule: after.sessions).isEmpty)
    }

    @Test func aUnaNocheDeSesionCorreLaDeEsaNoche() throws {
        let after = try #require(PlanEngine.postpone(lunes, to: miercoles, in: plan))
        #expect(after == PlanEngine.skip(lunes, in: plan))
    }

    @Test func aUnaNocheLibreNoMueveElResto() throws {
        // El domingo 27 está a dos noches del viernes, pero el lunes 28 queda pegado.
        let domingo = lunes.adding(days: 6)
        let after = try #require(PlanEngine.postpone(lunes, to: domingo, in: plan))
        #expect(after.session(on: miercoles) == plan.session(on: miercoles))
        #expect(after.session(on: viernes) == plan.session(on: viernes))
        #expect(after.session(on: domingo)?.recipe == plan.session(on: lunes)?.recipe)
        #expect(after.session(on: lunes.adding(days: 7))?.recipe == .coolOnly)
    }

    @Test func noDejaLaNocheDespuesDeOtraSesion() {
        #expect(PlanEngine.postpone(lunes, to: jueves, in: plan) == nil)
        #expect(!PlanEngine.postponeNights(for: lunes, in: plan).contains(jueves))
    }

    @Test func soloHaciaDelanteYDentroDelPlan() {
        #expect(PlanEngine.postpone(miercoles, to: miercoles, in: plan) == nil)
        #expect(PlanEngine.postpone(miercoles, to: martes, in: plan) == nil)
        #expect(PlanEngine.postpone(lunes, to: plan.end.adding(days: 1), in: plan) == nil)
    }

    @Test func soloSesionesCompletasPendientes() {
        #expect(PlanEngine.postpone(martes, to: miercoles, in: plan) == nil)
        var hecha = plan
        hecha.sessions[0].status = .done
        #expect(PlanEngine.postpone(lunes, to: martes, in: hecha) == nil)
        #expect(PlanEngine.postponeNights(for: lunes, in: hecha).isEmpty)
    }

    @Test func respetaElBloqueoPorIntervencionEstetica() {
        // Intervención el 23 de noviembre: bloqueado hasta el 23 de diciembre.
        let e = Eligibility(lastAestheticProcedure: LocalDay(year: 2026, month: 11, day: 23))
        #expect(PlanEngine.postpone(lunes, to: martes, in: plan, eligibility: e) == nil)
        #expect(PlanEngine.postpone(lunes, to: miercoles, in: plan, eligibility: e) != nil)
    }

    @Test func nochesQueSePuedenElegir() {
        let nights = PlanEngine.postponeNights(for: lunes, in: plan, within: 7)
        #expect(nights == [martes, miercoles, viernes, lunes.adding(days: 6), lunes.adding(days: 7)])
    }

    @Test func proximoDiaQueToca() {
        #expect(PlanEngine.nextNight(afterSkipping: lunes, in: plan) == miercoles)
        var ultima = plan
        ultima.sessions.removeAll { $0.day > lunes }
        ultima.end = lunes
        #expect(PlanEngine.nextNight(afterSkipping: lunes, in: ultima) == nil)
    }

    /// Ninguna noche ofrecida, en ningún plan, rompe el manual ni pierde lo que se pospone.
    @Test func todasLasNochesOfrecidasRespetanElManual() {
        for template in PlanTemplate.all {
            let p = PlanEngine.generate(PlanRequest(template: template.id, start: lunes))
            for s in p.sessions where s.recipe.isFullSession {
                if let next = PlanEngine.nextNight(afterSkipping: s.day, in: p) {
                    #expect(PlanEngine.postpone(s.day, to: next, in: p) == PlanEngine.skip(s.day, in: p))
                }
                for night in PlanEngine.postponeNights(for: s.day, in: p) {
                    let after = PlanEngine.postpone(s.day, to: night, in: p)!
                    #expect(RuleValidator.validate(schedule: after.sessions).isEmpty)
                    #expect(after.session(on: night)?.recipe == s.recipe)
                    #expect(Set(after.sessions.map(\.day)).count == after.sessions.count)
                }
            }
        }
    }

    @Test func deshacerDevuelveElPlanSoloSiNoHaCambiadoNada() throws {
        let after = try #require(PlanEngine.postpone(lunes, to: martes, in: plan))
        let undo = PostponeUndo(day: lunes, target: martes, before: plan, after: after, madeOn: lunes)
        #expect(undo.restored(from: after, tonight: lunes) == plan)
        // La noche siguiente ya no: la sesión volvería a un día pasado.
        #expect(undo.restored(from: after, tonight: martes) == nil)
        // Ni si el plan ha cambiado después: se perdería ese cambio.
        var changed = after
        changed.sessions[1].status = .done
        #expect(undo.restored(from: changed, tonight: lunes) == nil)
    }

    @Test func avisaSiUnaSesionYaNoCabe() throws {
        var corto = plan
        corto.end = viernes
        corto.sessions.removeAll { $0.day > viernes }
        let after = try #require(PlanEngine.postpone(lunes, to: martes, in: corto))
        #expect(PostponeUndo(day: lunes, target: martes, before: corto, after: after, madeOn: lunes).losesSession)
        let largo = try #require(PlanEngine.postpone(lunes, to: martes, in: plan))
        #expect(!PostponeUndo(day: lunes, target: martes, before: plan, after: largo, madeOn: lunes).losesSession)
    }
}

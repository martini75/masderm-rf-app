import Foundation
import Testing
@testable import PlanEngine

@Suite("Avance de cada plan")
struct PlanProgressTests {
    let lunes = LocalDay(year: 2026, month: 12, day: 21)

    private func plan(_ id: PlanTemplateID, weeks: Int? = nil, done: Int = 0) -> Plan {
        var plan = PlanEngine.generate(PlanRequest(template: id, start: lunes, weeks: weeks, weekdays: [1, 3, 5]))
        let indices = plan.sessions.indices.filter { plan.sessions[$0].recipe.isFullSession || id == .coolOnly }
        for i in indices.prefix(done) { plan.sessions[i].status = .done }
        return plan
    }

    @Test func todosDuran12SemanasMenosIniciacion() {
        for t in PlanTemplate.all {
            #expect(t.defaultWeeks == (t.id == .initiation ? 2 : 12), "\(t.name)")
        }
    }

    @Test(arguments: PlanTemplateID.allCases)
    func hacerTodoElPlanCierraElAnillo(_ id: PlanTemplateID) {
        let target = PlanTemplate.template(id).targetSessions
        #expect(PlanProgress(of: id, in: [plan(id, done: target)]).status == .completed)
        #expect(PlanProgress(of: id, in: [plan(id, done: target - 1)]).status == .active)
    }

    @Test func mantenimientoSon3SesionesPorSemana() {
        let plan = PlanEngine.generate(PlanRequest(template: .maintenance, start: lunes))
        #expect(plan.fullSessionCount == 36)
        #expect(Set(plan.sessions.filter(\.recipe.isFullSession).map(\.day.isoWeekday)) == [1, 3, 5])
    }

    @Test func estados() {
        let plans = [plan(.firmness, done: 9), plan(.official, done: 3), plan(.eyeContour)]
        let firmeza = PlanProgress(of: .firmness, in: plans)
        #expect(firmeza.status == .active && firmeza.fraction == 0.25)
        #expect(PlanProgress(of: .official, in: plans).status == .paused)
        #expect(PlanProgress(of: .eyeContour, in: plans).status == .notStarted)
        #expect(PlanProgress(of: .antiWrinkle, in: plans).status == .notStarted)
        #expect(PlanProgress(of: .official, in: []).fraction == 0)
    }

    @Test func elCoolDeLosDiasSueltosNoLlenaElAnillo() {
        var p = plan(.official)
        for i in p.sessions.indices where !p.sessions[i].recipe.isFullSession { p.sessions[i].status = .done }
        #expect(PlanProgress(of: .official, in: [p]).done == 0)
        #expect(PlanProgress(of: .official, in: [p]).coolNights == 48)
        #expect(PlanProgress(of: .coolOnly, in: [plan(.coolOnly, done: 3)]).coolNights == 0)
    }

    @Test func volverAUnPlanSumaLoHechoYSoloPideLoQueFalta() throws {
        let antes = [plan(.official, done: 2), plan(.firmness, done: 10)]
        let weeks = try #require(PlanProgress(of: .firmness, in: antes).remainingWeeks)
        #expect(weeks == 9) // faltan 26 sesiones
        let vuelta = plan(.firmness, weeks: weeks, done: 26)
        #expect(PlanProgress(of: .firmness, in: [vuelta] + antes).status == .completed)
        #expect(PlanProgress(of: .eyeContour, in: antes).remainingWeeks == nil)
        #expect(PlanProgress(of: .firmness, in: [plan(.firmness, done: 36)]).remainingWeeks == nil)
    }

    @Test func iniciacionNoSumaIntentosDistintos() {
        let p = PlanProgress(of: .initiation, in: [plan(.initiation, done: 3), plan(.initiation, done: 4)])
        #expect(p.done == 4 && p.target == 6 && p.remainingWeeks == nil)
    }

    @Test(arguments: [PlanTemplateID.official, .maintenance, .firmness, .coolOnly])
    func alargarUnPlanEmpezadoConservaLoHecho(_ id: PlanTemplateID) {
        let corto = plan(id, weeks: 4, done: 5)
        let largo = PlanEngine.extendToFullLength(corto, weekdays: [1, 3, 5], from: lunes.adding(days: 12))
        #expect(largo.end == lunes.adding(days: 83))
        #expect(Array(largo.sessions.prefix(corto.sessions.count)) == corto.sessions)
        #expect(RuleValidator.validate(schedule: largo.sessions).isEmpty)
        #expect(PlanProgress(of: id, in: [largo]).done == 5)
        #expect(largo.sessions.filter { $0.recipe.isFullSession || id == .coolOnly }.count
                == PlanTemplate.template(id).targetSessions)
    }

    @Test func alargarUnPlanYaTerminadoNoInventaSesionesPasadas() {
        let hoy = lunes.adding(days: 40)
        let largo = PlanEngine.extendToFullLength(plan(.official, weeks: 4), from: hoy)
        #expect(!largo.sessions.contains { $0.day > lunes.adding(days: 27) && $0.day < hoy })
        #expect(largo.session(on: hoy) != nil)
    }

    @Test func iniciacionYLosPlanesCompletosNoCambian() {
        for id in [PlanTemplateID.initiation, .firmness] {
            #expect(PlanEngine.extendToFullLength(plan(id), weekdays: [1, 3, 5], from: lunes) == plan(id))
        }
    }

    // MARK: Sesiones que el plan olvidaba

    @Test func cambiarLosDiasConLaSesionDeHoyHechaNoLaOlvida() {
        let hecho = plan(.official, done: 1)
        let nuevo = PlanEngine.changeWeekdays([2, 4, 6], in: hecho, from: lunes)
        #expect(nuevo.session(on: lunes)?.status == .done)
        #expect(nuevo.sessions.filter { $0.day == lunes }.count == 1)
        #expect(nuevo.session(on: lunes.adding(days: 1))?.recipe == .coolOnly)
        #expect(RuleValidator.validate(schedule: nuevo.sessions).isEmpty)
        #expect(PlanProgress(of: .official, in: [nuevo]).done == 1)
    }

    @Test func cambiarLosDiasConLaSesionPendienteLaRehace() {
        let nuevo = PlanEngine.changeWeekdays([2, 4, 6], in: plan(.official), from: lunes)
        #expect(nuevo.session(on: lunes)?.recipe == .coolOnly)
        #expect(nuevo.session(on: lunes.adding(days: 1))?.recipe.isFullSession == true)
    }

    @Test func recuperaDelHistorialUnaSesionOlvidada() {
        // El domingo hizo una sesión y el plan rehecho tiene ahí solo COOL y sesión el lunes siguiente.
        let domingo = lunes.adding(days: 6)
        let p = PlanEngine.restoreDone(.officialA, on: domingo, in: plan(.official))
        #expect(p.session(on: domingo)?.status == .done)
        #expect(PlanProgress(of: .official, in: [p]).done == 1)
        #expect(p.session(on: domingo.adding(days: 1))?.recipe == .coolOnly)
        #expect(RuleValidator.validate(schedule: p.sessions).isEmpty)
        #expect(PlanEngine.restoreDone(.officialA, on: domingo, in: p) == p)
    }

    @Test func noRecuperaDosVecesNiCuentaElCool() {
        let hecho = plan(.official, done: 1)
        #expect(PlanEngine.restoreDone(.officialA, on: lunes, in: hecho) == hecho)
        #expect(PlanEngine.restoreDone(.coolOnly, on: lunes.adding(days: 1), in: hecho) == hecho)
        // Una sesión recuperada otra noche deja esa noche aplazada: no se cuenta otra vez.
        let recuperada = PlanEngine.complete(lunes, on: lunes.adding(days: 1), in: plan(.official))
        #expect(PlanEngine.restoreDone(.officialA, on: lunes.adding(days: 1), in: recuperada) == recuperada)
    }

    // MARK: Día 1

    @Test func sinEmpezarNoCuentaDias() {
        let p = plan(.official)
        #expect(p.dayNumber(on: lunes.adding(days: 5)) == nil)
        #expect(p.dayCount == 84)
    }

    @Test(arguments: [PlanTemplateID.official, .firmness, .maintenance, .coolOnly])
    func elDia1EsElPrimeroHechoYDuraSusSemanasCompletas(_ id: PlanTemplateID) {
        let antes = plan(id)
        let jueves = lunes.adding(days: 3)
        let p = PlanEngine.markStarted(antes, on: jueves, weekdays: [1, 3, 5])
        #expect(p.dayNumber(on: jueves) == 1)
        #expect(p.dayNumber(on: jueves.adding(days: 7)) == 8)
        #expect(p.dayCount == 84)
        #expect(Array(p.sessions.prefix(antes.sessions.count)) == antes.sessions)
        #expect(p.sessions.filter { $0.day >= jueves && ($0.recipe.isFullSession || id == .coolOnly) }.count
                == PlanTemplate.template(id).targetSessions)
        #expect(RuleValidator.validate(schedule: p.sessions).isEmpty)
        #expect(PlanEngine.markStarted(p, on: jueves.adding(days: 1)) == p)
    }

    @Test func empezarElMismoDiaNoCambiaElCalendario() {
        var igual = PlanEngine.markStarted(plan(.official), on: lunes)
        #expect(igual.startedOn == lunes)
        igual.startedOn = nil
        #expect(igual == plan(.official))
    }

    @Test func iniciacionEmpezadaTardeConservaSuCalendario() {
        let p = PlanEngine.markStarted(plan(.initiation), on: lunes.adding(days: 2))
        #expect(p.sessions == plan(.initiation).sessions && p.end == plan(.initiation).end)
        #expect(p.dayNumber(on: lunes.adding(days: 2)) == 1)
    }

    @Test func losPlanesGuardadosSinDia1SeLeen() throws {
        let data = try JSONEncoder().encode(plan(.official))
        #expect(!String(decoding: data, as: UTF8.self).contains("startedOn"))
        #expect(try JSONDecoder().decode(Plan.self, from: data).startedOn == nil)
    }
}

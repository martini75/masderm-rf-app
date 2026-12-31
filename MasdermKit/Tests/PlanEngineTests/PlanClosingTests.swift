import DeviceKnowledge
import Testing
@testable import PlanEngine

private let lunes = LocalDay(year: 2026, month: 9, day: 28)

private func plan(_ id: PlanTemplateID, start: LocalDay = lunes, weeks: Int? = nil, done: Int = 0) -> Plan {
    var plan = PlanEngine.generate(PlanRequest(template: id, start: start, weeks: weeks, weekdays: [1, 3, 5]))
    let indices = plan.sessions.indices.filter { plan.sessions[$0].recipe.isFullSession || id == .coolOnly }
    for i in indices.prefix(done) { plan.sessions[i].status = .done }
    if done > 0 { plan.startedOn = start }
    return plan
}

@Suite("Cierre del plan")
struct PlanClosingTests {
    @Test func enMarchaNoHayCierre() {
        #expect(PlanClosing(plans: [plan(.firmness, done: 35)], tonight: lunes.adding(days: 83)) == nil)
        #expect(PlanClosing(plans: [], tonight: lunes) == nil)
    }

    @Test func seCompletaConLaUltimaSesionSinEsperarAlFinal() {
        #expect(PlanClosing(plans: [plan(.firmness, done: 36)], tonight: lunes.adding(days: 81)) == .completed)
    }

    @Test func seAcabanLasSemanasYFaltanSesiones() {
        let fin = lunes.adding(days: 84)
        #expect(PlanClosing(plans: [plan(.firmness, done: 31)], tonight: fin) == .unfinished(sessions: 5, weeks: 2))
        #expect(PlanClosing(plans: [plan(.firmness)], tonight: fin) == .unfinished(sessions: 36, weeks: nil))
        #expect(PlanClosing(plans: [plan(.initiation, done: 4)], tonight: fin) == .unfinished(sessions: 2, weeks: nil))
    }

    @Test func conElAparatoBloqueadoNoSeProponeNada() {
        let bloqueado = PlanEngine.generate(PlanRequest(template: .firmness, start: lunes,
            eligibility: Eligibility(contraindications: [Contraindication.allCases[0]])))
        #expect(PlanClosing(plans: [bloqueado], tonight: lunes.adding(days: 100)) == nil)
    }

    @Test func repetirUnPlanCompletadoEmpiezaOtraVuelta() {
        let primera = plan(.maintenance, done: 36)
        let segunda = plan(.maintenance, start: lunes.adding(days: 84), done: 2)
        let p = PlanProgress(of: .maintenance, in: [segunda, primera])
        #expect(p.done == 2 && p.status == .active && p.completedRounds == 1 && p.remainingWeeks == 12)
        #expect(PlanClosing(plans: [segunda, primera], tonight: lunes.adding(days: 90)) == nil)
        // Al dejarla a medias, el plan sigue constando como completado.
        let otro = plan(.firmness, start: lunes.adding(days: 100))
        #expect(PlanProgress(of: .maintenance, in: [otro, segunda, primera]).status == .completed)
        // Iniciación también se puede repetir.
        let ini = PlanProgress(of: .initiation, in: [plan(.initiation, done: 1), plan(.initiation, done: 6)])
        #expect(ini.done == 1 && ini.completedRounds == 1)
    }

    @Test func dosVueltasCompletas() {
        let plans = [plan(.maintenance, start: lunes.adding(days: 84), done: 36), plan(.maintenance, done: 36)]
        let p = PlanProgress(of: .maintenance, in: plans)
        #expect(p.status == .completed && p.completedRounds == 1)
        #expect(PlanClosing(plans: plans, tonight: lunes.adding(days: 170)) == .completed)
    }

    @Test func siguientePaso() {
        let next = { (id: PlanTemplateID, goal: PlanTemplateID?) in PlanTemplate.template(id).nextStep(goal: goal) }
        #expect(next(.initiation, .antiWrinkle) == .antiWrinkle)
        #expect(next(.initiation, nil) == .official)
        #expect(next(.firmness, .antiWrinkle) == .maintenance)
        #expect(next(.maintenance, nil) == .maintenance)
        #expect(next(.coolOnly, .firmness) == .coolOnly)
    }
}

@Suite("Antes y ahora")
struct SkinJourneyTests {
    private func record(_ day: Int, _ a: Int, _ b: Int, _ scale: SkinScale = .firmness) -> SkinRecord {
        SkinRecord(day: lunes.adding(days: day), scores: [scale: a, .radiance: b])
    }
    private func journey(_ plans: [Plan], _ records: [SkinRecord], day: Int) throws -> SkinJourney {
        try #require(SkinJourney(plans: plans, records: records, tonight: lunes.adding(days: day)))
    }

    @Test func cadaPlanPreguntaPorSuObjetivoYLuminosidad() {
        for t in PlanTemplate.all { #expect(t.skinScales.count == 2 && t.skinScales.last == .radiance) }
        #expect(PlanTemplate.template(.antiWrinkle).skinScales.first == .wrinkles)
    }

    @Test func preguntaElDia1YEnLasSemanas4y8() throws {
        let p = [plan(.firmness, done: 1)]
        #expect(try journey([plan(.firmness)], [], day: 0).pendingReview(skipped: nil) == 0)
        let inicio = [record(0, 2, 3)]
        #expect(try journey(p, inicio, day: 27).pendingReview(skipped: nil) == nil)
        #expect(try journey(p, inicio, day: 28).pendingReview(skipped: nil) == 4)
        #expect(try journey(p, inicio, day: 28).pendingReview(skipped: 4) == nil)
        #expect(try journey(p, inicio, day: 56).pendingReview(skipped: 4) == 8)
        #expect(try journey(p, inicio + [record(57, 3, 3)], day: 60).pendingReview(skipped: nil) == nil)
        #expect(try journey(p, inicio, day: 84).pendingReview(skipped: nil) == 12)
    }

    @Test func compararConElPuntoDePartida() throws {
        let j = try journey([plan(.firmness, done: 23)], [record(0, 1, 1), record(0, 2, 3), record(56, 4, 3)], day: 56)
        #expect(j.canCompare && j.baselineIsDayOne && j.completedWeeks == 8 && j.nextReviewWeek == 12)
        #expect(j.changes == [.init(scale: .firmness, before: 2, now: 4), .init(scale: .radiance, before: 3, now: 3)])
    }

    @Test func sinPuntoDePartidaNoCompara() throws {
        let j = try journey([plan(.firmness, done: 23)], [record(56, 3, 4)], day: 56)
        #expect(!j.canCompare && !j.baselineIsDayOne && j.changes.allSatisfy { $0.before == nil })
        let fin = try journey([plan(.firmness, done: 36)], [record(56, 3, 4), record(83, 4, 4)], day: 83)
        #expect(fin.canCompare && !fin.baselineIsDayOne)
    }

    @Test func unRegistroDeOtroPlanNoValeSiNoTieneSusPreguntas() throws {
        let j = try journey([plan(.antiWrinkle)], [record(-1, 4, 4)], day: 0)
        #expect(j.baseline == nil && j.pendingReview(skipped: nil) == 0)
        // El del final de Firmeza sí sirve para empezar Mantenimiento.
        #expect(try journey([plan(.maintenance)], [record(-1, 4, 4)], day: 0).pendingReview(skipped: nil) == nil)
        #expect(try journey([plan(.maintenance)], [record(-30, 4, 4)], day: 0).pendingReview(skipped: nil) == 0)
    }

    @Test func alRetomarUnPlanSigueConSuPuntoDePartida() throws {
        // 31 de 36 hechas en 12 semanas y 2 semanas más.
        let plans = [plan(.firmness, start: lunes.adding(days: 84), weeks: 2, done: 1), plan(.firmness, done: 31)]
        let j = try journey(plans, [record(0, 2, 2), record(84, 4, 4)], day: 90)
        #expect(j.baseline?.day == lunes && j.completedWeeks == 10)
        #expect(j.pendingReview(skipped: nil) == nil)
    }

    @Test func laValoracionFinalSePideUnaVez() throws {
        let p = [plan(.firmness, done: 36)]
        #expect(try journey(p, [record(0, 2, 2), record(56, 3, 3)], day: 81).needsFinalRecord)
        #expect(try !journey(p, [record(0, 2, 2), record(81, 3, 3)], day: 120).needsFinalRecord)
        #expect(try !journey([plan(.initiation, done: 6)], [], day: 12).needsFinalRecord)
    }

    @Test func iniciacionNoPregunta() throws {
        #expect(try journey([plan(.initiation, done: 1)], [], day: 3).pendingReview(skipped: nil) == nil)
    }
}

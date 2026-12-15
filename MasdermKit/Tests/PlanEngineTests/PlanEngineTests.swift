import Testing
@testable import PlanEngine
import DeviceKnowledge

@Suite("Reglas del manual en sesiones sueltas")
struct SessionRuleTests {
    @Test func sesionesOficialesSonValidasYSuman20Min() {
        for r in [SessionRecipe.officialA, .officialB] {
            #expect(RuleValidator.validate(r).isEmpty)
            #expect(r.totalSeconds == 20 * 60)
            #expect(r.seconds(in: .radiofrequency) == 8 * 60)
            #expect(r.seconds(in: .nonRadiofrequency) == 8 * 60)
            #expect(r.seconds(in: .cool) == 4 * 60)
        }
    }

    @Test func masDe20MinutosSeRechaza() {
        let r = SessionRecipe(id: "x", name: "x", functions: [.rf, .eye, .ems, .jaw, .cool, .cool])
        #expect(RuleValidator.validate(r).contains(.sessionTooLong(seconds: 24 * 60)))
    }

    @Test func masDe8MinutosDeRFSeRechaza() {
        let r = SessionRecipe(id: "x", name: "x", functions: [.clean, .importing, .rf])
        #expect(RuleValidator.validate(r).contains(.groupTooLong(.radiofrequency, seconds: 12 * 60)))
    }

    @Test func masDe8MinutosSinRFSeRechaza() {
        let r = SessionRecipe(id: "x", name: "x", functions: [.ems, .jaw, .ems])
        #expect(RuleValidator.validate(r).contains(.groupTooLong(.nonRadiofrequency, seconds: 12 * 60)))
    }

    @Test func masDe4MinutosDeCoolSeRechaza() {
        let r = SessionRecipe(id: "x", name: "x", functions: [.cool, .rf, .cool])
        #expect(RuleValidator.validate(r).contains(.groupTooLong(.cool, seconds: 8 * 60)))
    }

    @Test func mismaFuncionComoMaximoDosVecesSeguidas() {
        #expect(RuleValidator.validate(SessionRecipe(id: "x", name: "x", functions: [.rf, .rf])).isEmpty)
        let tres = SessionRecipe(id: "x", name: "x", functions: [.ems, .ems, .ems])
        #expect(RuleValidator.validate(tres).contains(.tooManyConsecutiveRepeats(.ems)))
    }

    @Test func nivelFueraDeRango() {
        let r = SessionRecipe(id: "x", name: "x", blocks: [SessionBlock(.rf, level: 4)])
        #expect(RuleValidator.validate(r).contains(.levelOutOfRange(.rf, 4)))
    }

    @Test func todasLasPlantillasSonValidas() {
        for t in PlanTemplate.all {
            for r in t.rotation { #expect(RuleValidator.validate(r).isEmpty, "\(t.name): \(r.name)") }
        }
    }

    /// Prueba exhaustiva: toda combinación de hasta 5 bloques que pase el validador cumple los límites.
    @Test func ningunaCombinacionValidaSuperaLosLimites() {
        var combos: [[DeviceFunction]] = []
        var frontier: [[DeviceFunction]] = [[]]
        for _ in 1...5 {
            frontier = frontier.flatMap { c in DeviceFunction.allCases.map { c + [$0] } }
            combos += frontier
        }
        var checked = 0
        for c in combos {
            let r = SessionRecipe(id: "x", name: "x", functions: c)
            if RuleValidator.validate(r).isEmpty {
                checked += 1
                #expect(r.totalSeconds <= 20 * 60)
                #expect(r.seconds(in: .radiofrequency) <= 8 * 60)
                #expect(r.seconds(in: .nonRadiofrequency) <= 8 * 60)
                #expect(r.seconds(in: .cool) <= 4 * 60)
            }
        }
        #expect(checked > 100)
    }
}

@Suite("Motor de planes")
struct PlanEngineTests {
    let lunes = LocalDay(year: 2026, month: 12, day: 14) // lunes

    @Test func diaDeLaSemana() {
        #expect(lunes.isoWeekday == 1)
        #expect(lunes.adding(days: 6).isoWeekday == 7)
        #expect(lunes.description == "2026-12-14")
    }

    @Test(arguments: PlanTemplateID.allCases)
    func ningunPlanRompeElManual(_ id: PlanTemplateID) {
        for offset in 0..<7 {
            for level in 1...3 {
                let plan = PlanEngine.generate(PlanRequest(template: id, start: lunes.adding(days: offset), level: level))
                #expect(RuleValidator.validate(schedule: plan.sessions).isEmpty)
                let days = plan.sessions.map(\.day)
                #expect(Set(days).count == days.count, "1 sesión al día")
            }
        }
    }

    @Test func diasPreferidosSeguidosNoGeneranNochesSeguidas() {
        let plan = PlanEngine.generate(PlanRequest(template: .firmness, start: lunes, weekdays: [1, 2, 3, 4, 5, 6, 7]))
        #expect(RuleValidator.validate(schedule: plan.sessions).isEmpty)
        let full = plan.sessions.filter(\.recipe.isFullSession).map(\.day)
        for (a, b) in zip(full, full.dropFirst()) { #expect(a.days(to: b) >= 2) }
    }

    @Test func oficialSigueLaTablaDelManual() {
        let plan = PlanEngine.generate(PlanRequest(template: .official, start: lunes))
        #expect(!plan.isDraft)
        #expect(plan.sessions.allSatisfy { !$0.isDraft })
        #expect(plan.sessions.count == 28)
        #expect(plan.fullSessionCount == 12)
        // Semanas 1 y 3: A el lunes, miércoles y viernes. Semanas 2 y 4: B esos días.
        for week in 0..<4 {
            let expected = week.isMultiple(of: 2) ? "A" : "B"
            for offset in 0..<7 {
                let day = lunes.adding(days: week * 7 + offset)
                let id = [0, 2, 4].contains(offset) ? expected : "COOL"
                #expect(plan.session(on: day)?.recipe.id == id, "semana \(week + 1), día \(offset + 1)")
            }
        }
    }

    @Test func iniciacionSiempreEnNivel1() {
        let plan = PlanEngine.generate(PlanRequest(template: .initiation, start: lunes, level: 3))
        #expect(plan.sessions.flatMap(\.recipe.blocks).compactMap(\.level).allSatisfy { $0 == 1 })
        #expect(plan.end == lunes.adding(days: 13))
    }

    @Test func soloCoolNoTieneSesionesCompletas() {
        let plan = PlanEngine.generate(PlanRequest(template: .coolOnly, start: lunes))
        #expect(plan.fullSessionCount == 0)
        #expect(plan.sessions.count == 28)
    }

    @Test func contraindicacionBloqueaTodo() {
        let e = Eligibility(contraindications: [.implantedMedicalDevice])
        let plan = PlanEngine.generate(PlanRequest(template: .official, start: lunes, eligibility: e))
        #expect(plan.sessions.isEmpty)
    }

    @Test func intervencionEsteticaBloqueaUnMes() {
        let e = Eligibility(lastAestheticProcedure: lunes)
        let plan = PlanEngine.generate(PlanRequest(template: .official, start: lunes, weeks: 8, eligibility: e))
        let firstAllowed = LocalDay(year: 2027, month: 1, day: 14)
        #expect(plan.sessions.allSatisfy { $0.day >= firstAllowed })
        #expect(!plan.sessions.isEmpty)
    }

    @Test func saltarseUnaNocheRecolocaRespetandoElDescanso() {
        let plan = PlanEngine.generate(PlanRequest(template: .official, start: lunes))
        let after = PlanEngine.skip(lunes, in: plan)
        #expect(after.session(on: lunes)?.status == .skipped)
        #expect(RuleValidator.validate(schedule: after.sessions).isEmpty)
        let full = after.sessions.filter { $0.status == .planned && $0.recipe.isFullSession }
        #expect(full.count == plan.fullSessionCount, "La sesión saltada se ha recolocado")
    }

    @Test func irritacionPasaASoloCool() {
        let plan = PlanEngine.generate(PlanRequest(template: .official, start: lunes))
        let after = PlanEngine.pauseForIrritation(from: lunes, days: 3, in: plan)
        for d in 0..<3 { #expect(after.session(on: lunes.adding(days: d))?.recipe == .coolOnly) }
        #expect(RuleValidator.validate(schedule: after.sessions).isEmpty)
    }

    @Test func noSePuedeAnadirUnaSesionLaNocheSiguiente() {
        let plan = PlanEngine.generate(PlanRequest(template: .official, start: lunes))
        let v = RuleValidator.canSchedule(.officialB, on: lunes.adding(days: 1), existing: plan.sessions)
        #expect(v.contains { if case .fullSessionsOnConsecutiveDays = $0 { true } else { false } })
    }
}

@Suite("Progresión y pausas")
struct ProgressionTests {
    @Test func subirNivelSoloSeSugiere() {
        let ok = SessionFeedback(level: 1, comfort: 5)
        #expect(LevelProgression.suggestion(currentLevel: 1, recent: [ok, ok]) == .keep)
        #expect(LevelProgression.suggestion(currentLevel: 1, recent: [ok, ok, ok]) == .suggestIncrease(to: 2))
        let top = SessionFeedback(level: 3, comfort: 5)
        #expect(LevelProgression.suggestion(currentLevel: 3, recent: [top, top, top]) == .keep)
    }

    @Test func irritacionSugiereBajarOPausar() {
        let irritada = SessionFeedback(level: 2, comfort: 3, redness: true)
        #expect(LevelProgression.suggestion(currentLevel: 2, recent: [irritada]) == .suggestDecrease(to: 1))
        let irritada1 = SessionFeedback(level: 1, comfort: 3, heat: true)
        #expect(LevelProgression.suggestion(currentLevel: 1, recent: [irritada1]) == .suggestPause)
    }

    @Test func pascua() {
        #expect(HolidayPause.easterSunday(year: 2027) == LocalDay(year: 2027, month: 3, day: 28))
        #expect(HolidayPause.easterSunday(year: 2026) == LocalDay(year: 2026, month: 4, day: 5))
        #expect(HolidayPause.season(for: LocalDay(year: 2026, month: 12, day: 25)) == .christmas)
        #expect(HolidayPause.season(for: LocalDay(year: 2027, month: 8, day: 10)) == .august)
        #expect(HolidayPause.season(for: LocalDay(year: 2027, month: 3, day: 25)) == .easter)
        #expect(HolidayPause.season(for: LocalDay(year: 2027, month: 5, day: 10)) == nil)
    }
}

@Suite("Recolocar sesiones")
struct SkipTests {
    @Test func elOrdenABSeMantieneAlSaltar() {
        let lunes = LocalDay(year: 2026, month: 12, day: 14)
        let plan = PlanEngine.generate(PlanRequest(template: .official, start: lunes))
        let after = PlanEngine.skip(lunes, in: plan)
        // Semana 1 lleva A, A, A; al saltar el lunes, la tercera A pasa al lunes de la semana 2
        // y las B se desplazan un hueco.
        #expect(after.session(on: lunes.adding(days: 2))?.recipe.id == "A")
        #expect(after.session(on: lunes.adding(days: 4))?.recipe.id == "A")
        #expect(after.session(on: lunes.adding(days: 7))?.recipe.id == "A")
        #expect(after.session(on: lunes.adding(days: 9))?.recipe.id == "B")
        #expect(RuleValidator.validate(schedule: after.sessions.filter { $0.status == .planned }).isEmpty)
    }
}

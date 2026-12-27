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
            for r in t.allRecipes { #expect(RuleValidator.validate(r).isEmpty, "\(t.name): \(r.name)") }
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
        let plan = PlanEngine.generate(PlanRequest(template: .official, start: lunes, weeks: 4))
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

    @Test func iniciacionSigueLasDosSemanasDeCristina() {
        let plan = PlanEngine.generate(PlanRequest(template: .initiation, start: lunes))
        let f = { (d: Int) in plan.session(on: lunes.adding(days: d))?.recipe.blocks.map(\.function) }
        #expect(f(0) == [.clean, .cool])
        #expect(f(1) == [.cool])
        #expect(f(2) == [.importing, .cool])
        #expect(f(3) == nil) // jueves: descanso
        #expect(f(4) == [.rf, .cool])
        #expect(f(5) == [.cool])
        #expect(f(6) == nil) // domingo: descanso
        #expect(f(7) == [.clean, .ems, .cool])
        #expect(f(9) == [.importing, .rf, .cool])
        #expect(f(11) == [.eye, .jaw, .cool])
        #expect(plan.fullSessionCount == 6)
    }

    @Test func iniciacionEmpiezaElLunesSiguiente() {
        let jueves = lunes.adding(days: 3)
        let plan = PlanEngine.generate(PlanRequest(template: .initiation, start: jueves))
        #expect(plan.session(on: jueves)?.recipe.id == "COOL")
        #expect(plan.session(on: lunes.adding(days: 7))?.recipe.blocks.map(\.function) == [.clean, .cool])
        #expect(plan.end == lunes.adding(days: 20))
        #expect(plan.fullSessionCount == 6)
    }

    @Test func planesSemanalesLunesMiercolesYViernes() {
        for id in [PlanTemplateID.antiWrinkle, .firmness, .ovalAndNeck, .eyeContour] {
            let plan = PlanEngine.generate(PlanRequest(template: id, start: lunes, weekdays: [2, 4]))
            for week in 0..<4 {
                for d in 0..<7 {
                    let s = plan.session(on: lunes.adding(days: week * 7 + d))
                    if [0, 2, 4].contains(d) { #expect(s?.recipe.isFullSession == true, "\(id) día \(d)") }
                    else { #expect(s?.recipe.id == "COOL", "\(id) día \(d)") }
                }
            }
        }
    }

    @Test func antiarrugasNoSuperaLos8MinutosDeRadiofrecuencia() {
        let t = PlanTemplate.template(.antiWrinkle)
        for r in t.allRecipes { #expect(r.seconds(in: .radiofrequency) <= SafetyLimits.maxSeconds(for: .radiofrequency)) }
        #expect(t.focus.map(\.function) == [.rf, .importing, .eye, .ems])
    }

    @Test func todosLosPlanesSonValidosEmpiecenElDiaQueEmpiecen() {
        for t in PlanTemplate.all {
            for d in 0..<7 {
                let plan = PlanEngine.generate(PlanRequest(template: t.id, start: lunes.adding(days: d), weeks: 6, level: 3))
                #expect(RuleValidator.validate(schedule: plan.sessions).isEmpty, "\(t.name) desde el día \(d)")
            }
        }
    }

    @Test func soloCoolNoTieneSesionesCompletas() {
        let plan = PlanEngine.generate(PlanRequest(template: .coolOnly, start: lunes))
        #expect(plan.fullSessionCount == 0)
        #expect(plan.sessions.count == 84)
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

@Suite("Cambios de Cristina del 18-12-2026")
struct CristinaDiciembreTests {
    let lunes = LocalDay(year: 2026, month: 12, day: 14)

    @Test func ovaloEmpiezaPorJawYNoEsIgualQueFirmeza() {
        let ovalo = PlanTemplate.template(.ovalAndNeck).allRecipes
        let firmeza = PlanTemplate.template(.firmness).allRecipes
        #expect(ovalo.allSatisfy { $0.blocks.map(\.function) == [.jaw, .rf, .ems, .importing, .cool] })
        #expect(ovalo.map(\.blocks) != firmeza.map(\.blocks))
        for r in ovalo { #expect(RuleValidator.validate(r).isEmpty) }
    }

    @Test func antiarrugasCoincideConLaTarea() {
        let t = PlanTemplate.template(.antiWrinkle)
        let f = { (d: Int) -> [DeviceFunction]? in
            if case .session(let r) = t.routineDay(week: 0, weekday: d) { r.blocks.map(\.function) } else { nil }
        }
        #expect(f(1) == [.importing, .rf, .ems, .cool])
        #expect(f(3) == [.rf, .eye, .ems, .jaw, .cool])
        #expect(f(5) == [.rf, .eye, .ems, .cool])
    }

    @Test func planesDeObjetivoRecomiendan8a12SemanasYDuran12() {
        for id in [PlanTemplateID.antiWrinkle, .firmness, .ovalAndNeck, .eyeContour] {
            let t = PlanTemplate.template(id)
            #expect(t.recommendedWeeks == 8...12)
            let plan = PlanEngine.generate(PlanRequest(template: id, start: lunes))
            #expect(plan.end == lunes.adding(days: 12 * 7 - 1))
        }
    }

    @Test func combinacionesDeDiasValidas() {
        #expect(SessionWeekdays.allValid.count == 7)
        #expect(SessionWeekdays.isValid([2, 4, 6]))
        #expect(SessionWeekdays.isValid([1, 3, 5]))
        #expect(!SessionWeekdays.isValid([1, 3, 7]), "domingo y lunes son noches seguidas")
        #expect(!SessionWeekdays.isValid([1, 2, 5]))
        #expect(!SessionWeekdays.isValid([2, 4]))
    }

    @Test(arguments: PlanTemplateID.allCases)
    func martesJuevesYSabado(_ id: PlanTemplateID) {
        let plan = PlanEngine.generate(PlanRequest(template: id, start: lunes, weekdays: [2, 4, 6]))
        #expect(RuleValidator.validate(schedule: plan.sessions).isEmpty)
        guard id != .maintenance, id != .coolOnly else { return }
        let full = Set(plan.sessions.filter(\.recipe.isFullSession).map(\.day.isoWeekday))
        #expect(full == [2, 4, 6], "\(id)")
    }

    @Test func lasSesionesMantienenSuOrdenEnLosDiasNuevos() {
        let normal = PlanEngine.generate(PlanRequest(template: .antiWrinkle, start: lunes))
        let movido = PlanEngine.generate(PlanRequest(template: .antiWrinkle, start: lunes, weekdays: [2, 4, 6]))
        for (from, to) in [(0, 1), (2, 3), (4, 5)] {
            #expect(movido.session(on: lunes.adding(days: to))?.recipe == normal.session(on: lunes.adding(days: from))?.recipe)
        }
        #expect(movido.session(on: lunes)?.recipe == .coolOnly)
    }

    @Test func oficialEnMartesJuevesYSabado() {
        let plan = PlanEngine.generate(PlanRequest(template: .official, start: lunes, weekdays: [2, 4, 6]))
        for week in 0..<4 {
            let expected = week.isMultiple(of: 2) ? "A" : "B"
            for offset in 0..<7 {
                let id = [1, 3, 5].contains(offset) ? expected : "COOL"
                #expect(plan.session(on: lunes.adding(days: week * 7 + offset))?.recipe.id == id)
            }
        }
    }

    @Test func iniciacionEnMartesJuevesYSabado() {
        let plan = PlanEngine.generate(PlanRequest(template: .initiation, start: lunes, weekdays: [2, 4, 6]))
        let f = { (d: Int) in plan.session(on: lunes.adding(days: d))?.recipe.blocks.map(\.function) }
        #expect(f(0) == [.cool])
        #expect(f(1) == [.clean, .cool])
        #expect(f(3) == [.importing, .cool])
        #expect(f(5) == [.rf, .cool])
        #expect(f(6) == nil) // domingo: descanso
        #expect(plan.fullSessionCount == 6)
    }

    @Test func diasNoValidosSeIgnoran() {
        let normal = PlanEngine.generate(PlanRequest(template: .firmness, start: lunes))
        let raro = PlanEngine.generate(PlanRequest(template: .firmness, start: lunes, weekdays: [1, 2, 3]))
        #expect(normal.sessions == raro.sessions)
    }

    @Test func cambiarDiasConElPlanEmpezado() {
        var plan = PlanEngine.generate(PlanRequest(template: .firmness, start: lunes))
        plan.sessions[0].status = .done // lunes hecho
        let martes = lunes.adding(days: 1)
        let after = PlanEngine.changeWeekdays([2, 4, 6], in: plan, from: martes)
        #expect(after.session(on: lunes)?.status == .done)
        #expect(after.start == plan.start && after.end == plan.end)
        // El martes iría justo después de la sesión del lunes: pasa a COOL.
        #expect(after.session(on: martes)?.recipe == .coolOnly)
        #expect(after.session(on: lunes.adding(days: 3))?.recipe.isFullSession == true) // jueves
        #expect(after.session(on: lunes.adding(days: 4))?.recipe == .coolOnly) // viernes
        #expect(after.session(on: lunes.adding(days: 8))?.recipe.isFullSession == true) // martes siguiente
        #expect(RuleValidator.validate(schedule: after.sessions).isEmpty)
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

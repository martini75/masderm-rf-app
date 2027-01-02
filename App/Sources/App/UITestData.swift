#if DEBUG
import Foundation
import SwiftData
import PlanEngine

/// Datos de ejemplo para las pruebas de interfaz. No existe en la versión que se publica.
@MainActor
enum UITestData {
    /// Con `-uitest-rapido` el reloj de la sesión va 60 veces más rápido: una función dura 4 segundos.
    static var clockSpeed: Double { ProcessInfo.processInfo.arguments.contains("-uitest-rapido") ? 60 : 1 }

    /// Con `-uitest-planes`: Iniciación completada, Oficial en pausa y Firmeza en curso, con 2 noches de COOL.
    static func seedPlansIfAsked(in context: ModelContext) {
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("-uitest-reset"),
           let name = arguments.first(where: { $0.hasPrefix("-uitest-caso-") })?.dropFirst("-uitest-caso-".count) {
            return seedResult(String(name), in: context)
        }
        guard arguments.contains("-uitest-reset"), arguments.contains("-uitest-planes") else { return }
        let profile = UserProfile(name: "Prueba", goals: [.firmness])
        profile.onboardingCompleted = true
        context.insert(profile)
        context.insert(DeviceRecord())
        let history: [(PlanTemplateID, daysAgo: Int, done: Int)] =
            [(.initiation, 90, 6), (.official, 70, 14), (.firmness, 30, 11)]
        for (id, daysAgo, done) in history {
            var plan = PlanEngine.generate(PlanRequest(template: id, start: .tonight.adding(days: -daysAgo),
                                                       weekdays: SessionWeekdays.standard))
            let full = plan.sessions.indices.filter { plan.sessions[$0].recipe.isFullSession }
            for i in full.prefix(done) { plan.sessions[i].status = .done }
            if id == .firmness {
                let cool = plan.sessions.indices.filter { !plan.sessions[$0].recipe.isFullSession }
                for i in cool.prefix(2) { plan.sessions[i].status = .done }
            }
            let stored = StoredPlan(plan: plan)
            stored.createdAt = .now.addingTimeInterval(-Double(daysAgo) * 86_400)
            context.insert(stored)
        }
        // `-uitest-semana-N`: además, N sesiones hechas esta semana (lunes, miércoles, viernes).
        let monday = LocalDay.tonight.adding(days: 1 - LocalDay.tonight.isoWeekday)
        for i in 0..<3 where (i + 1...3).contains(where: { arguments.contains("-uitest-semana-\($0)") }) {
            let night = monday.adding(days: 2 * i)
            let date = Calendar.current.date(bySettingHour: 21, minute: 0, second: 0, of: night.date()) ?? night.date()
            let log = SessionLog(date: date, recipe: .officialA)
            log.runs = SessionRecipe.officialA.blocks.map { FunctionRun(function: $0.function, level: $0.level, seconds: $0.seconds) }
            context.insert(log)
        }
        try? context.save()
    }

    /// `-uitest-caso-…`: Firmeza en la semana 8, sin punto de partida, a falta de la última sesión o acabada con 31 de 36.
    private static func seedResult(_ name: String, in context: ModelContext) {
        let (daysAgo, done) = switch name {
        case "ultima": (83, 35)
        case "faltan": (84, 31)
        default: (56, 23)
        }
        let profile = UserProfile(name: "Prueba", goals: [.firmness])
        profile.onboardingCompleted = true
        context.insert(profile)
        context.insert(DeviceRecord())
        let start = LocalDay.tonight.adding(days: -daysAgo)
        var plan = PlanEngine.generate(PlanRequest(template: .firmness, start: start, weekdays: SessionWeekdays.standard))
        plan.startedOn = start
        let full = plan.sessions.indices.filter { plan.sessions[$0].recipe.isFullSession }
        for i in full.prefix(done) { plan.sessions[i].status = .done }
        if name == "ultima", let last = full.last {
            // La última cae siempre en esta noche, sea el día que sea.
            var session = plan.sessions[last]
            plan.sessions.removeAll { $0.day >= session.day }
            session.day = .tonight
            plan.sessions.append(session)
        }
        let stored = StoredPlan(plan: plan)
        stored.createdAt = start.date()
        context.insert(stored)
        if name != "sin-inicio" { context.insert(SkinCheck(date: noon(start), scores: [.firmness: 2, .radiance: 3])) }
        try? context.save()
    }

    private static func noon(_ day: LocalDay) -> Date { day.date().addingTimeInterval(12 * 3600) }
}
#endif

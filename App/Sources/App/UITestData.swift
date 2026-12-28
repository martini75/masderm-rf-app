#if DEBUG
import Foundation
import SwiftData
import PlanEngine

/// Datos de ejemplo para las pruebas de interfaz. No existe en la versión que se publica.
@MainActor
enum UITestData {
    /// Con `-uitest-planes`: Iniciación completada, Oficial en pausa y Firmeza en curso, con 2 noches de COOL.
    static func seedPlansIfAsked(in context: ModelContext) {
        let arguments = ProcessInfo.processInfo.arguments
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
}
#endif

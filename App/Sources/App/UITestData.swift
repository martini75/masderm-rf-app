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
        try? context.save()
    }
}
#endif

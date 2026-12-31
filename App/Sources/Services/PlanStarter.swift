import Foundation
import SwiftData
import PlanEngine

/// Empieza un plan, o continúa uno a medias, y lo deja como plan actual. Es el único sitio que lo hace después de la bienvenida.
@MainActor
enum PlanStarter {
    /// - Parameter sessionDays: días de tratamiento elegidos. nil para conservar los de siempre.
    static func start(_ id: PlanTemplateID, sessionDays: Set<Int>? = nil, in context: ModelContext) {
        let profile = (try? context.fetch(FetchDescriptor<UserProfile>()))?.first
        if let sessionDays, id != .coolOnly { profile?.preferredWeekdays = sessionDays.sorted() }
        let newestFirst = FetchDescriptor<StoredPlan>(sortBy: [SortDescriptor(\.createdAt, order: .reverse)])
        let plans = ((try? context.fetch(newestFirst)) ?? []).compactMap(\.plan)
        let logs = (try? context.fetch(FetchDescriptor<SessionLog>())) ?? []
        // Si esta noche ya se ha hecho la sesión, el plan nuevo empieza mañana: el manual permite 1 al día.
        let doneTonight = logs.contains { $0.performed.night == .tonight }
        let plan = PlanEngine.generate(PlanRequest(
            template: id, start: doneTonight ? .tonight.adding(days: 1) : .tonight,
            weeks: PlanProgress(of: id, in: plans).remainingWeeks,
            weekdays: profile.map { Set($0.preferredWeekdays) },
            eligibility: profile?.eligibility ?? .init()))
        context.insert(StoredPlan(plan: plan))
        try? context.save()
    }
}

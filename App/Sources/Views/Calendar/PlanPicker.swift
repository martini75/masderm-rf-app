import SwiftUI
import SwiftData
import Brand
import PlanEngine

/// Lista de planes para empezar uno o continuar uno a medias. Va dentro de un `NavigationStack`.
struct PlanPicker: View {
    @Environment(\.brand) private var brand
    @Environment(\.modelContext) private var context
    @Query(sort: \StoredPlan.createdAt, order: .reverse) private var plans: [StoredPlan]
    @Query private var profiles: [UserProfile]
    let onStart: () -> Void

    var body: some View {
        let started = plans.compactMap(\.plan)
        List(PlanTemplate.all) { t in
            let progress = PlanProgress(of: t.id, in: started)
            NavigationLink {
                PlanDetailView(template: t,
                               chooseTitle: progress.remainingWeeks == nil ? "Empezar este plan" : "Continuar este plan",
                               sessionDays: Set(profiles.first?.preferredWeekdays ?? [])) { days in
                    PlanStarter.start(t.id, sessionDays: days, in: context)
                    onStart()
                }
            } label: {
                HStack(alignment: .top, spacing: 14) {
                    PlanRing(progress: progress).frame(width: 46, height: 46)
                    VStack(alignment: .leading) {
                        Text(t.name).font(brand.font(.headline, weight: .semibold)).foregroundStyle(brand.ink)
                        Text(t.summary).font(brand.font(.footnote)).foregroundStyle(brand.inkSecondary)
                    }
                }
            }
            .accessibilityIdentifier("plan.row.\(t.id.rawValue)")
        }
        .navigationTitle("Planes")
    }
}

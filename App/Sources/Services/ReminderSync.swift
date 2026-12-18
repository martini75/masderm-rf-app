import SwiftUI
import SwiftData
import Reminders
import PlanEngine

/// Vista invisible que mantiene los recordatorios al día.
///
/// Reprograma cuando cambia el plan (sesión hecha, saltada, recolocada, plan nuevo),
/// cuando cambian las preferencias y cada vez que la app vuelve a primer plano.
/// Solo lee el plan: nunca lo modifica.
struct ReminderSync: View {
    @Environment(\.scenePhase) private var scenePhase
    @Query private var profiles: [UserProfile]
    @Query(sort: \StoredPlan.createdAt, order: .reverse) private var plans: [StoredPlan]

    private struct Key: Hashable {
        var planData: Data?
        var preferences: ReminderPreferences?
        var active: Bool
    }

    private var key: Key {
        Key(planData: plans.first?.data, preferences: profiles.first?.reminderPreferences,
            active: scenePhase == .active)
    }

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .accessibilityHidden(true)
            .task(id: key) { await sync() }
    }

    private func sync() async {
        guard scenePhase == .active else { return }
        let preferences = profiles.first?.reminderPreferences ?? ReminderPreferences(enabled: false, hour: 21)
        let requests = ReminderPlanner.requests(for: plans.first?.plan, preferences: preferences, now: .now)
        await NotificationService.shared.replaceReminders(with: requests)
        // Si la sesión de hoy ya no está pendiente, el aviso pospuesto sobra.
        if plans.first?.plan?.session(on: LocalDay(.now))?.status != .planned || !preferences.enabled {
            await NotificationService.shared.cancelSnoozes()
        }
    }
}

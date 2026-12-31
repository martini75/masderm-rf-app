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
        var later: Date?
        var pausedUntil: Date?
        var active: Bool
    }

    private var key: Key {
        Key(planData: plans.first?.data, preferences: profiles.first?.reminderPreferences,
            later: LaterReminder.shared.fireDate, pausedUntil: plans.first?.pausedUntil, active: scenePhase == .active)
    }

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .accessibilityHidden(true)
            .task(id: key) { await sync() }
            // Al desactivar los recordatorios se quita también el aviso pospuesto. Solo en ese momento:
            // «Más tarde hoy» se puede pedir con los recordatorios desactivados.
            .onChange(of: profiles.first?.remindersEnabled) { old, new in
                if old == true, new == false { Task { await LaterReminder.shared.cancel() } }
            }
    }

    private func sync() async {
        guard scenePhase == .active else { return }
        let preferences = profiles.first?.reminderPreferences ?? ReminderPreferences(enabled: false, hour: 21)
        let later = LaterReminder.shared
        // Si la sesión de hoy ya no está pendiente, el aviso pospuesto sobra.
        if plans.first?.plan?.session(on: .tonight)?.status != .planned {
            await later.cancel()
        } else {
            await later.refresh()
        }
        let requests = ReminderPlanner.requests(for: plans.first?.plan, preferences: preferences, now: .now,
                                                postponedNight: later.fireDate == nil ? nil : .tonight)
        await NotificationService.shared.replaceReminders(with: requests)
        await NotificationService.shared.replacePauseEnd(
            plans.first?.pauseEnd.flatMap {
                Calendar.current.date(bySettingHour: preferences.hour, minute: preferences.minute, second: 0, of: $0.date())
            })
    }
}

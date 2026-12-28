import SwiftUI
import SwiftData
import DeviceKnowledge
import PlanEngine
import SessionPlayer

/// Guarda la sesión en curso en cada paso y la registra al terminar, entera o parcial.
/// Es el único sitio que crea un `SessionLog`.
@MainActor
enum SessionRecorder {
    /// Hay una sesión en pantalla: no se puede cerrar sola aunque cambie la noche.
    static var isPlaying = false

    // MARK: Sesión en curso

    static func keep(_ snapshot: SessionSnapshot, in context: ModelContext) {
        if let open = openSessions(context).first {
            open.snapshot = snapshot
        } else {
            context.insert(OpenSession(snapshot: snapshot))
        }
        try? context.save()
    }

    static func discard(in context: ModelContext) {
        openSessions(context).forEach { context.delete($0) }
        try? context.save()
    }

    /// Una sesión a medias de otra noche ya no se puede retomar: queda registrada con lo que se hizo.
    static func closeExpired(in context: ModelContext, now: Date = .now) {
        guard let open = openSessions(context).first else { return }
        guard let snapshot = open.snapshot else { return discard(in: context) }
        guard !snapshot.canResume(at: now) else { return }
        let recipe = snapshot.player.recipe
        record(recipe, blocks: snapshot.appliedBlocks(at: now), date: snapshot.startedAt, planDay: snapshot.planDay,
               feedback: SessionFeedback(level: recipe.usualLevel, comfort: 4), note: "", in: context)
        discard(in: context)
    }

    /// Recupera en el plan actual las sesiones del historial que había olvidado (antes pasaba al cambiar los
    /// días la misma noche). Solo las registradas con este plan ya empezado: las de antes son del anterior.
    static func restoreForgotten(in context: ModelContext) {
        let latest = FetchDescriptor<StoredPlan>(sortBy: [SortDescriptor(\.createdAt, order: .reverse)])
        guard let stored = (try? context.fetch(latest))?.first, let plan = stored.plan else { return }
        let eligibility = (try? context.fetch(FetchDescriptor<UserProfile>()))?.first?.eligibility ?? .init()
        let logs = (try? context.fetch(FetchDescriptor<SessionLog>(sortBy: [SortDescriptor(\.date)]))) ?? []
        let repaired = logs.filter { $0.date >= stored.createdAt }.reduce(plan) {
            PlanEngine.restoreDone($1.appliedRecipe, on: .night(of: $1.date), in: $0, eligibility: eligibility)
        }
        guard repaired != plan else { return }
        stored.plan = repaired
        try? context.save()
    }

    private static func openSessions(_ context: ModelContext) -> [OpenSession] {
        (try? context.fetch(FetchDescriptor<OpenSession>())) ?? []
    }

    // MARK: Registro

    /// - Parameters:
    ///   - blocks: lo que se ha aplicado de verdad. Si es menos que la receta, la sesión queda como parcial.
    ///   - date: cuándo se empezó. Decide la noche que cuenta para el descanso.
    static func record(_ recipe: SessionRecipe, blocks: [AppliedBlock], date: Date, planDay: LocalDay?,
                       feedback: SessionFeedback, note: String, in context: ModelContext) {
        guard !blocks.isEmpty else { return }
        let log = SessionLog(date: date, recipe: recipe)
        log.runs = blocks.map {
            FunctionRun(function: $0.function, level: $0.function.hasLevels ? feedback.level : nil, seconds: $0.seconds)
        }
        log.comfort = feedback.comfort
        log.redness = feedback.redness
        log.heat = feedback.heat
        log.itching = feedback.itching
        log.note = note
        context.insert(log)

        let device = (try? context.fetch(FetchDescriptor<DeviceRecord>()))?.first
        if let device {
            // Una sesión apuntada después puede ser anterior a la última carga: esa batería ya no cuenta.
            if device.lastChargeAt.map({ $0 < date }) ?? true {
                device.usedSecondsSinceCharge += blocks.reduce(0) { $0 + $1.seconds }
            }
            for b in blocks where b.function.hasLevels { device.lastLevelByFunction[b.function.rawValue] = feedback.level }
        }
        let latest = FetchDescriptor<StoredPlan>(sortBy: [SortDescriptor(\.createdAt, order: .reverse)])
        if let stored = (try? context.fetch(latest))?.first, var plan = stored.plan {
            // Cuenta la noche en que se empezó, aunque se guarde pasada la hora de corte.
            let night = LocalDay.night(of: date)
            if let planDay {
                let eligibility = (try? context.fetch(FetchDescriptor<UserProfile>()))?.first?.eligibility ?? .init()
                plan = PlanEngine.complete(planDay, on: night, in: plan, eligibility: eligibility)
            }
            if feedback.hasIrritation {
                plan = PlanEngine.pauseForIrritation(from: night.adding(days: 1), in: plan)
            }
            stored.plan = plan
        }
        try? context.save()
    }
}

extension SessionRecipe {
    var usualLevel: Int { blocks.compactMap(\.level).first ?? 1 }
}

/// Vista invisible que registra las sesiones a medias que ya no se pueden retomar y las que el plan olvidó.
struct OpenSessionSync: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.modelContext) private var context

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .accessibilityHidden(true)
            .task(id: scenePhase) {
                guard scenePhase == .active, !SessionRecorder.isPlaying else { return }
                SessionRecorder.closeExpired(in: context)
                SessionRecorder.restoreForgotten(in: context)
            }
    }
}

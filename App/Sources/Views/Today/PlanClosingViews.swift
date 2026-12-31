import SwiftUI
import SwiftData
import Brand
import PlanEngine

/// «Tu plan» en Hoy cuando el plan ha acabado: completado, con sesiones sin hacer o en pausa.
struct PlanClosingCard: View {
    @Environment(\.brand) private var brand
    @Environment(\.modelContext) private var context
    let stored: StoredPlan
    let closing: PlanClosing
    let progress: PlanProgress
    let onSeeResult: () -> Void
    let onNextStep: () -> Void

    private var name: String { PlanTemplate.template(progress.templateID).name }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 16) {
                PlanRing(progress: progress).frame(width: 76, height: 76)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(brand.font(.headline, weight: .semibold))
                    Text(detail).font(brand.font(.callout)).foregroundStyle(brand.inkSecondary)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("today.closing")
            buttons
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(brand.surfaceMuted)
    }

    private var title: String {
        if let day = stored.pauseEnd { return "En pausa hasta el \(day.date().formatted(.dateTime.day().month(.wide)))" }
        switch closing {
        case .completed: return "¡Plan completado!"
        case .unfinished(let n, _): return n == 1 ? "Te falta 1 sesión" : "Te faltan \(n) sesiones"
        }
    }

    private var detail: String {
        if stored.pauseEnd != nil { return "Puedes volver antes si quieres." }
        let count = "\(name): \(progress.done) de \(progress.target) hechas."
        switch closing {
        case .completed: return count
        case .unfinished(_, let weeks?): return "\(count) Con \(weeksText(weeks)) más puedes completarlo."
        case .unfinished(_, nil): return "\(count) Han acabado sus semanas, pero puedes empezarlo otra vez."
        }
    }

    private func weeksText(_ n: Int) -> String { n == 1 ? "1 semana" : "\(n) semanas" }

    @ViewBuilder private var buttons: some View {
        if stored.pauseEnd != nil {
            Button("Volver ahora") { onNextStep() }
                .buttonStyle(.brandSecondary)
                .accessibilityIdentifier("closing.resume")
        } else {
            switch closing {
            case .completed:
                Button("Elegir el siguiente paso") { onNextStep() }
                    .buttonStyle(.brandPrimary)
                    .accessibilityIdentifier("closing.next")
                Button("Ver mi resultado") { onSeeResult() }
                    .buttonStyle(.brandSecondary)
                    .accessibilityIdentifier("closing.result")
            case .unfinished(_, let weeks):
                Button(weeks.map { "Seguir \(weeksText($0)) más" } ?? "Empezar de nuevo") {
                    PlanStarter.start(progress.templateID, in: context)
                }
                .buttonStyle(.brandPrimary)
                .accessibilityIdentifier("closing.continue")
                Button("Elegir otro paso") { onNextStep() }
                    .buttonStyle(.brandSecondary)
                    .accessibilityIdentifier("closing.next")
            }
        }
    }
}

/// Pantalla de plan completado. Desde aquí se elige el siguiente paso.
struct PlanCompletedSheet: View {
    @Environment(\.brand) private var brand
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \StoredPlan.createdAt, order: .reverse) private var plans: [StoredPlan]
    @Query(sort: \SkinCheck.date) private var checks: [SkinCheck]
    @State private var showsNextStep = false
    @State private var showsCheck = false
    /// Se fija al abrir: al elegir otro plan, la pantalla no cambia mientras se cierra.
    @State private var started: [Plan] = []

    var body: some View {
        NavigationStack {
            ScrollView {
                if let plan = started.first,
                   let journey = SkinJourney(plans: started, records: checks.map(\.record), tonight: .tonight) {
                    content(plan, journey)
                }
            }
            .background(brand.surface)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cerrar") { dismiss() } } }
            .navigationDestination(isPresented: $showsNextStep) { NextStepView { dismiss() } }
        }
        .onAppear { if started.isEmpty { started = plans.compactMap(\.plan) } }
    }

    private func content(_ plan: Plan, _ journey: SkinJourney) -> some View {
        let progress = PlanProgress(of: plan.templateID, in: started)
        return VStack(alignment: .leading, spacing: 18) {
            VStack(spacing: 14) {
                ZStack {
                    CoralRing(progress: 1, glow: false)
                    Image(systemName: "checkmark").font(.system(size: 40, weight: .light)).foregroundStyle(brand.coral)
                }
                .frame(width: 118, height: 118).padding(7)
                .accessibilityHidden(true)
                Text("¡Plan completado!").font(brand.font(.largeTitle, weight: .light))
                    .accessibilityIdentifier("closing.completed")
                Text("\(journey.template.name) · \(progress.done) de \(progress.target) sesiones")
                    .font(brand.font(.callout)).foregroundStyle(brand.inkSecondary)
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)

            if !journey.template.skinReviewWeeks.isEmpty {
                SectionTitle("Antes y ahora")
                if journey.needsFinalRecord {
                    Text(journey.baseline == nil ? "Valora cómo ves hoy tu piel. Te servirá de punto de partida."
                                                 : "Valora cómo ves hoy tu piel y compárala con la de antes.")
                        .font(brand.font(.callout)).foregroundStyle(brand.inkSecondary)
                    Button("Valorar mi piel") { showsCheck = true }
                        .buttonStyle(.brandSecondary)
                        .accessibilityIdentifier("closing.skin")
                } else {
                    SkinComparison(journey: journey, showsText: false)
                }
            }
            Button("Elegir el siguiente paso") { showsNextStep = true }
                .buttonStyle(.brandPrimary)
                .accessibilityIdentifier("closing.next")
        }
        .padding(20)
        .sheet(isPresented: $showsCheck) {
            NavigationStack {
                SkinCheckForm(journey: journey) { showsCheck = false }
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Ahora no") { showsCheck = false } } }
            }
        }
    }
}

/// Qué hacer al acabar un plan: el que se recomienda, otro objetivo o una pausa.
struct NextStepView: View {
    private enum Choice { case recommended, other, pause }

    @Environment(\.brand) private var brand
    @Environment(\.modelContext) private var context
    @Query(sort: \StoredPlan.createdAt, order: .reverse) private var plans: [StoredPlan]
    @Query private var profiles: [UserProfile]
    let onDone: () -> Void
    @State private var choice = Choice.recommended
    @State private var pauseEnd = Calendar.current.date(byAdding: .day, value: 14, to: .now) ?? .now
    @State private var showsPlans = false

    private var started: [Plan] { plans.compactMap(\.plan) }
    private var current: PlanTemplate { PlanTemplate.template(started.first?.templateID ?? .official) }
    private var recommended: PlanTemplate {
        PlanTemplate.template(current.nextStep(goal: profiles.first?.goals.first?.suggestedTemplate))
    }
    private var recommendedTitle: String {
        recommended.id == current.id ? "Seguir con \(recommended.name)" : recommended.name
    }
    private var recommendedDetail: String {
        let weeks = PlanProgress(of: recommended.id, in: started).remainingWeeks ?? recommended.defaultWeeks
        let routine = recommended.id == .coolOnly ? "4 minutos de COOL al día" : "\(recommended.sessionsPerWeek) sesiones por semana"
        return "\(routine) durante \(weeks) \(weeks == 1 ? "semana" : "semanas")."
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("¿Qué quieres hacer ahora?").font(brand.font(.largeTitle, weight: .light))
                option(.recommended, recommendedTitle, recommendedDetail, tag: "Recomendado")
                option(.other, "Trabajar otro objetivo", "Antiarrugas, Firmeza, Óvalo facial, Contorno de ojos…")
                option(.pause, "Hacer una pausa",
                       "Masderm contempla una pausa opcional cada 3 meses, en vacaciones. Tú eliges cuándo volver.")
                if choice == .pause {
                    DatePicker("Volver el", selection: $pauseEnd,
                               in: (Calendar.current.date(byAdding: .day, value: 1, to: .now) ?? .now)...,
                               displayedComponents: .date)
                        .font(brand.font(.callout))
                    Text("Si permites los avisos, te lo recordaremos ese día.")
                        .font(brand.font(.footnote)).foregroundStyle(brand.inkSecondary)
                }
                Button(actionTitle) { confirm() }
                    .buttonStyle(.brandPrimary)
                    .accessibilityIdentifier("next.confirm")
                Button("Decidirlo más tarde") { onDone() }.buttonStyle(.brandSecondary)
                Text("Si lo dejas para más tarde, te esperará en la pantalla Hoy.")
                    .font(brand.font(.footnote)).foregroundStyle(brand.inkSecondary)
            }
            .padding(20)
        }
        .background(brand.surface)
        .navigationDestination(isPresented: $showsPlans) { PlanPicker { onDone() } }
    }

    private var actionTitle: String {
        switch choice {
        case .recommended: recommended.id == current.id ? recommendedTitle : "Empezar \(recommended.name)"
        case .other: "Ver los planes"
        case .pause: "Hacer la pausa"
        }
    }

    private func confirm() {
        switch choice {
        case .recommended:
            PlanStarter.start(recommended.id, in: context)
            onDone()
        case .other:
            showsPlans = true
        case .pause:
            plans.first?.pausedUntil = Calendar.current.startOfDay(for: pauseEnd)
            try? context.save()
            Task {
                // Al volver el permiso, `ReminderSync` programa el aviso.
                await NotificationService.shared.requestAuthorization()
                onDone()
            }
        }
    }

    private func option(_ value: Choice, _ title: String, _ detail: String, tag: String? = nil) -> some View {
        let selected = choice == value
        return Button { choice = value } label: {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 5) {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 8) { optionTitle(title); if let tag { BrandTag(tag).fixedSize() } }
                        VStack(alignment: .leading, spacing: 4) { optionTitle(title); if let tag { BrandTag(tag) } }
                    }
                    Text(detail).font(brand.font(.subheadline)).foregroundStyle(brand.inkSecondary)
                }
                Spacer(minLength: 0)
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.title3).foregroundStyle(brand.coral)
            }
            .multilineTextAlignment(.leading)
            .padding(16)
            .background(selected ? brand.coral.opacity(0.08) : brand.surfaceMuted)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("next.\(value)")
    }

    private func optionTitle(_ title: String) -> some View {
        Text(title).font(brand.font(.headline, weight: .semibold)).foregroundStyle(brand.ink)
    }
}

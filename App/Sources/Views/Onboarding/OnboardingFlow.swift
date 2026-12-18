import SwiftUI
import SwiftData
import Brand
import DeviceKnowledge
import PlanEngine

/// Primer arranque, menos de 2 minutos: bienvenida, objetivos, cuestionario de
/// contraindicaciones, intervenciones estéticas, piel y plan.
struct OnboardingFlow: View {
    @Environment(\.brand) private var brand
    @Environment(\.modelContext) private var context

    enum Step: Int, CaseIterable { case welcome, goals, safety, aesthetic, skin, plan }
    @State private var step: Step = .welcome

    @State private var name = ""
    @State private var goals: Set<Goal> = []
    @State private var answers: [Contraindication: Bool] = [:]
    @State private var hadProcedure = false
    @State private var procedureDate = Date.now
    @State private var skinType: SkinType = .normal
    @State private var sensitive = false
    @State private var actives = false
    @State private var template: PlanTemplateID = .initiation
    @State private var planDetail: PlanTemplate?
    @State private var sessionDays: Set<Int> = SessionWeekdays.standard

    private var contraindications: Set<Contraindication> { Set(answers.filter(\.value).map(\.key)) }

    var body: some View {
        VStack(spacing: 0) {
            ProgressView(value: Double(step.rawValue + 1), total: Double(Step.allCases.count))
                .tint(brand.coral)
                .padding(.horizontal)
            ScrollView {
                VStack(alignment: .leading, spacing: 20) { content }
                    .padding(20)
                    .foregroundStyle(brand.ink)
                    .tint(brand.coral)
            }
            VStack(spacing: 10) {
                Button(step == .plan ? "Empezar" : "Continuar", action: next)
                    .buttonStyle(.brandPrimary)
                    .disabled(!canContinue)
                    .accessibilityIdentifier("onboarding.next")
                if step != .welcome {
                    Button("Atrás") { step = Step(rawValue: step.rawValue - 1) ?? .welcome }
                        .buttonStyle(.brandSecondary)
                }
            }
            .padding(20)
        }
        .background(brand.surface)
        .environment(\.colorScheme, .light)
    }

    @ViewBuilder private var content: some View {
        switch step {
        case .welcome:
            Text(brand.config.brandName)
                .font(.system(size: 40, weight: .thin))
                .frame(maxWidth: .infinity)
                .padding(.top, 40)
            SectionTitle("Radiofrecuencia en casa")
                .frame(maxWidth: .infinity)
            Text("Tu RF Face Device Plus no registra nada. Esta app planifica tus sesiones, te guía en tiempo real y te enseña a usarlo bien.")
                .font(brand.font(.body))
            TextField("¿Cómo te llamas?", text: $name,
                      prompt: Text("¿Cómo te llamas?").foregroundStyle(brand.inkSecondary))
                .textContentType(.givenName)
                .foregroundStyle(brand.ink)
                .padding(12)
                .background(brand.surfaceMuted)
            LegalNotice()

        case .goals:
            SectionTitle("Tus objetivos")
            Text("Elige uno o varios. Te propondremos un plan.").font(brand.font(.callout))
            ForEach(Goal.allCases) { g in
                Toggle(g.title, isOn: Binding(
                    get: { goals.contains(g) },
                    set: { isOn in
                        if isOn { goals.insert(g) } else { goals.remove(g) }
                    }))
            }

        case .safety:
            SectionTitle("Antes de empezar")
            Text("Estas preguntas salen del manual del aparato. Tus respuestas se quedan en tu iPhone.")
                .font(brand.font(.callout))
            ForEach(Contraindication.allCases) { c in
                Toggle(c.question, isOn: Binding(
                    get: { answers[c] ?? false },
                    set: { answers[c] = $0 }))
                .font(brand.font(.callout))
            }
            if !contraindications.isEmpty {
                Text("Con lo que has indicado, el manual desaconseja usar el aparato. Consulta con tu médico. Podrás ver el tutorial, pero la app no planificará sesiones.")
                    .font(brand.font(.callout, weight: .semibold))
                    .foregroundStyle(brand.coralDeep)
            }

        case .aesthetic:
            SectionTitle("Intervenciones estéticas")
            Toggle("¿Te has hecho bótox, hilos tensores u otra intervención estética en el último mes?", isOn: $hadProcedure)
            if hadProcedure {
                DatePicker("Fecha", selection: $procedureDate, in: ...Date.now, displayedComponents: .date)
                Text("Hay que esperar al menos 1 mes y consultar con tu especialista. Bloquearemos las sesiones hasta esa fecha.")
                    .font(brand.font(.callout))
                    .foregroundStyle(brand.coralDeep)
            }

        case .skin:
            SectionTitle("Tu piel")
            Picker("Tipo de piel", selection: $skinType) {
                ForEach(SkinType.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            Toggle("Piel sensible", isOn: $sensitive)
            Toggle("Uso retinoides, ácidos o exfoliantes", isOn: $actives)
            if actives {
                Text("Evita productos muy irritantes los días de sesión, salvo si solo usas COOL.")
                    .font(brand.font(.footnote))
                    .foregroundStyle(brand.inkSecondary)
            }

        case .plan:
            SectionTitle("Tu plan")
            Text("Te recomendamos empezar por Iniciación: 2 semanas en nivel 1.").font(brand.font(.callout))
            ForEach(PlanTemplate.all) { t in
                Button { planDetail = t } label: {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(t.name).font(brand.font(.headline, weight: .semibold))
                            Text(t.summary).font(brand.font(.footnote)).foregroundStyle(brand.inkSecondary)
                        }
                        Spacer()
                        Image(systemName: template == t.id ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(brand.coral)
                    }
                    .padding(14)
                    .background(template == t.id ? brand.coral.opacity(0.08) : brand.surfaceMuted)
                }
                .buttonStyle(.plain)
                .accessibilityHint("Muestra para qué sirve el plan y su rutina")
            }
            SectionTitle("Tus días de tratamiento")
            SessionDaysPicker(days: $sessionDays)
            .sheet(item: $planDetail) { t in
                NavigationStack {
                    PlanDetailView(template: t, sessionDays: sessionDays) { days in
                        template = t.id
                        sessionDays = days
                        planDetail = nil
                    }
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cerrar") { planDetail = nil } } }
                }
            }
        }
    }

    private var canContinue: Bool {
        switch step {
        case .welcome: !name.trimmingCharacters(in: .whitespaces).isEmpty
        case .goals: !goals.isEmpty
        default: true
        }
    }

    private func next() {
        if step == .goals, let g = goals.first { template = goals.count == 1 ? g.suggestedTemplate : .initiation }
        guard step == .plan else {
            step = Step(rawValue: step.rawValue + 1) ?? .plan
            return
        }
        finish()
    }

    private func finish() {
        let profile = UserProfile(name: name, goals: Array(goals), skinType: skinType)
        profile.sensitiveSkin = sensitive
        profile.usesRetinoidsOrAcids = actives
        profile.contraindications = contraindications
        profile.contraindicationsAnsweredAt = .now
        profile.lastAestheticProcedure = hadProcedure ? procedureDate : nil
        profile.preferredWeekdays = sessionDays.sorted()
        profile.onboardingCompleted = true
        context.insert(profile)
        context.insert(DeviceRecord())

        let plan = PlanEngine.generate(PlanRequest(
            template: template, start: LocalDay(.now),
            weekdays: Set(profile.preferredWeekdays), level: 1, eligibility: profile.eligibility))
        context.insert(StoredPlan(plan: plan))
        try? context.save()
    }
}

#Preview { OnboardingFlow().modelContainer(for: AppSchema.models, inMemory: true) }

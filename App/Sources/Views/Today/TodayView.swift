import SwiftUI
import SwiftData
import Brand
import DeviceKnowledge
import PlanEngine
import SessionPlayer

struct TodayView: View {
    @Environment(\.brand) private var brand
    @Environment(\.modelContext) private var context
    @Query private var profiles: [UserProfile]
    @Query(sort: \StoredPlan.createdAt, order: .reverse) private var plans: [StoredPlan]
    @Query private var devices: [DeviceRecord]
    @Query(sort: \SessionLog.date, order: .reverse) private var logs: [SessionLog]
    @State private var sessionToPlay: SessionRecipe?

    private var profile: UserProfile? { profiles.first }
    private var plan: Plan? { plans.first?.plan }
    private var today: LocalDay { LocalDay(.now) }
    private var todaySession: ScheduledSession? { plan?.session(on: today) }
    private var doneToday: Bool { logs.contains { Calendar.current.isDateInToday($0.date) } }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    Text("Hola, \(profile?.name ?? "")")
                        .font(brand.font(.largeTitle, weight: .light))

                    if let block = profile?.eligibility.blocks(today) {
                        notice(block.description)
                    }

                    SectionTitle("Hoy")
                    todayCard

                    if let season = HolidayPause.season(for: today) {
                        notice(pauseText(season))
                    }

                    SectionTitle("Tu aparato")
                    batteryCard

                    SectionTitle("Próximos días")
                    upcoming

                    LegalNotice()
                }
                .padding(20)
            }
            .navigationTitle(brand.config.brandName)
            .navigationBarTitleDisplayMode(.inline)
            .fullScreenCover(item: $sessionToPlay) { recipe in
                GuidedSessionView(recipe: recipe)
            }
        }
    }

    @ViewBuilder private var todayCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            if doneToday {
                Label("Sesión de hoy hecha", systemImage: "checkmark.seal")
                    .font(brand.font(.headline, weight: .semibold))
                Text("El manual permite 1 sesión al día. Mañana, protección solar.")
                    .font(brand.font(.callout))
            } else if let s = todaySession, s.status == .planned {
                HStack {
                    Text(s.recipe.name).font(brand.font(.title2, weight: .semibold))
                    if s.isDraft { BrandTag("Borrador") }
                }
                Text(s.recipe.functionsSummary).font(brand.font(.callout)).foregroundStyle(brand.inkSecondary)
                Text("\(s.recipe.totalSeconds / 60) minutos").font(brand.font(.footnote))
                Button("Empezar sesión") { sessionToPlay = s.recipe }
                    .buttonStyle(.brandPrimary)
                    .accessibilityIdentifier("today.start")
                if s.recipe.isFullSession {
                    Button("Hoy no puedo") { skipToday() }
                        .buttonStyle(.brandSecondary)
                        .accessibilityIdentifier("today.skip")
                }
            } else {
                if todaySession?.status == .skipped {
                    Text("Sesión aplazada").font(brand.font(.title2, weight: .semibold))
                    Text("La hemos movido al próximo día que toca. Puedes verlo en el calendario.")
                        .font(brand.font(.callout)).foregroundStyle(brand.inkSecondary)
                } else {
                    Text("Hoy descansas").font(brand.font(.title2, weight: .semibold))
                }
                Text("Si quieres, puedes hacer 4 minutos de COOL.").font(brand.font(.callout))
                Button("Hacer COOL") { sessionToPlay = .coolOnly }
                    .buttonStyle(.brandSecondary)
                    .disabled(profile?.eligibility.blocks(today) != nil)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(brand.surfaceMuted)
    }

    private var batteryCard: some View {
        let est = BatteryEstimator(usedSeconds: devices.first?.usedSecondsSinceCharge ?? 0)
        return HStack {
            Image(systemName: est.shouldCharge ? "battery.25" : "battery.75")
                .font(.title2).foregroundStyle(est.shouldCharge ? brand.coralDeep : brand.ink)
            VStack(alignment: .leading) {
                Text("Batería estimada: \(Int(est.remainingFraction * 100)) %").font(brand.font(.headline))
                Text(est.shouldCharge ? "Cárgalo antes de la próxima sesión (unas 3 h)."
                                      : "Te quedan unas \(est.remainingSessions) sesiones completas.")
                    .font(brand.font(.footnote)).foregroundStyle(brand.inkSecondary)
            }
            Spacer()
            if devices.first != nil {
                Button("Cargado") { markCharged() }
                    .font(brand.font(.footnote, weight: .semibold))
                    .foregroundStyle(brand.coral)
                    .accessibilityLabel("He cargado el aparato")
                    .accessibilityIdentifier("today.charged")
            }
        }
        .padding(16)
        .background(brand.surfaceMuted)
    }

    /// El aparato no avisa de la carga: la usuaria lo marca aquí y la estimación vuelve al 100 %.
    private func markCharged() {
        guard let d = devices.first else { return }
        d.usedSecondsSinceCharge = 0
        d.lastChargeAt = .now
        context.insert(ChargeEvent())
        try? context.save()
    }

    /// Igual que «No puedo esa noche» del calendario: la sesión se corre al siguiente hueco válido.
    private func skipToday() {
        guard let stored = plans.first, let plan = stored.plan else { return }
        stored.plan = PlanEngine.skip(today, in: plan, eligibility: profile?.eligibility ?? .init())
        try? context.save()
    }

    private var upcoming: some View {
        VStack(spacing: 0) {
            ForEach(1..<8, id: \.self) { offset in
                let day = today.adding(days: offset)
                let s = plan?.session(on: day)
                HStack {
                    Text(day.date().formatted(.dateTime.weekday(.wide).day()))
                        .font(brand.font(.callout))
                    Spacer()
                    Text(s?.recipe.name ?? "Descanso")
                        .font(brand.font(.callout, weight: s?.recipe.isFullSession == true ? .semibold : .regular))
                        .foregroundStyle(s?.recipe.isFullSession == true ? brand.coral : brand.inkSecondary)
                }
                .padding(.vertical, 10)
                Divider()
            }
        }
    }

    private func notice(_ text: String) -> some View {
        Text(text)
            .font(brand.font(.callout))
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(brand.coral.opacity(0.1))
            .overlay(Rectangle().frame(width: 3).foregroundStyle(brand.coral), alignment: .leading)
    }

    private func pauseText(_ s: HolidayPause.Season) -> String {
        let name = switch s { case .christmas: "Navidad"; case .easter: "Semana Santa"; case .august: "agosto" }
        return "Es \(name): si quieres, puedes hacer una pausa del aparato. Las cremas puedes seguir usándolas."
    }
}

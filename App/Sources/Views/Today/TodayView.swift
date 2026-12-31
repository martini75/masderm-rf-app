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
    @Environment(\.scenePhase) private var scenePhase
    @Query private var openSessions: [OpenSession]
    @State private var sessionToPlay: PlayableSession?
    @State private var sessionToLog: ScheduledSession?
    @State private var sessionToPostpone: ScheduledSession?
    @Query(sort: \SkinCheck.date) private var checks: [SkinCheck]
    @State private var sheet: PlanSheet?

    private enum PlanSheet: Hashable, Identifiable {
        case skin(week: Int), completed, nextStep
        var id: Self { self }
    }

    private var profile: UserProfile? { profiles.first }
    private var plan: Plan? { plans.first?.plan }
    private var today: LocalDay { .tonight }
    private var todaySession: ScheduledSession? { plan?.session(on: today) }
    private var doneToday: Bool { performed.contains { $0.night == today } }
    /// Sesión empezada y sin registrar.
    private var open: SessionSnapshot? { openSessions.first?.snapshot }
    /// Lo registrado más lo que esté a medias: también cuenta para el descanso.
    private var performed: [PerformedSession] {
        logs.map(\.performed) + (open.map { [$0.performed(at: .now)] } ?? [])
    }
    /// Solo lo registrado: una sesión a medias llena su tramo al terminarla o registrarla.
    private var week: WeekProgress? {
        plan.map { WeekProgress(plan: $0, performed: logs.map(\.performed), tonight: today) }
    }
    private var started: [Plan] { plans.compactMap(\.plan) }
    /// El plan ha acabado. Con el uso del aparato bloqueado no se propone otro.
    private var closing: PlanClosing? {
        profile?.eligibility.blocks(today) == nil ? PlanClosing(plans: started, tonight: today) : nil
    }
    private var paused: Bool { closing != nil && plans.first?.pauseEnd != nil }
    /// De madrugada `today` todavía es la noche de ayer.
    private var isPastMidnight: Bool { today < LocalDay(.now) }
    private var missed: [ScheduledSession] {
        (plan.map { PlanEngine.missedSessions(in: $0, before: today) } ?? []).filter { $0.day != open?.planDay }
    }

    /// Regla del manual que impide hacer esta sesión ahora, contando lo que se ha hecho de verdad.
    private func violation(_ recipe: SessionRecipe) -> RuleViolation? {
        RuleValidator.blocksPerforming(recipe, on: today, performed: performed, eligibility: profile?.eligibility ?? .init())
    }

    var body: some View {
        // Al volver a la app se recalcula qué noche es.
        let _ = scenePhase
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    Text("Hola, \(profile?.name ?? "")")
                        .font(brand.font(.largeTitle, weight: .light))

                    if let block = profile?.eligibility.blocks(today) {
                        notice(block.description)
                    }

                    if let closing, let stored = plans.first, let plan {
                        SectionTitle("Tu plan")
                        PlanClosingCard(stored: stored, closing: closing,
                                        progress: PlanProgress(of: plan.templateID, in: started),
                                        onSeeResult: { sheet = .completed }, onNextStep: { sheet = .nextStep })
                    }

                    skinReview

                    if let week, week.target > 0, closing == nil || (closing == .completed && !paused) {
                        SectionTitle("Tu semana")
                        WeekCard(week: week, tonight: today)
                    }

                    if !paused || open != nil || doneToday {
                        SectionTitle("Hoy")
                        if let open { openCard(open) } else { todayCard }
                    }

                    if !missed.isEmpty, !paused {
                        SectionTitle("Sesiones anteriores")
                        missedCard
                    }

                    if let season = HolidayPause.season(for: today) {
                        notice(pauseText(season))
                    }

                    SectionTitle("Tu aparato")
                    batteryCard

                    if closing == nil || (1..<8).contains(where: { plan?.session(on: today.adding(days: $0)) != nil }) {
                        SectionTitle("Próximos días")
                        upcoming
                    }

                    LegalNotice()
                }
                .padding(20)
            }
            .navigationTitle(brand.config.brandName)
            .navigationBarTitleDisplayMode(.inline)
            .fullScreenCover(item: $sessionToPlay, onDismiss: celebrateIfCompleted) { session in
                GuidedSessionView(session)
            }
            .sheet(item: $sessionToLog, onDismiss: celebrateIfCompleted) { PastSessionForm(session: $0) }
            .sheet(item: $sheet) { sheet in
                switch sheet {
                case .skin(let week): SkinReviewSheet(week: week)
                case .completed: PlanCompletedSheet()
                case .nextStep:
                    NavigationStack {
                        NextStepView { self.sheet = nil }
                            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cerrar") { self.sheet = nil } } }
                    }
                }
            }
            .sheet(item: $sessionToPostpone) { session in
                if let stored = plans.first {
                    PostponeSheet(session: session, stored: stored, eligibility: profile?.eligibility ?? .init())
                }
            }
        }
    }

    /// Al volver de la sesión que completa el plan se enseña el resultado, una sola vez.
    private func celebrateIfCompleted() {
        guard closing == .completed, let stored = plans.first, !stored.closingSeen else { return }
        stored.closingSeen = true
        try? context.save()
        sheet = .completed
    }

    /// Toca valorar la piel. Con el plan completado se pide en su propia pantalla.
    @ViewBuilder private var skinReview: some View {
        if closing != .completed, !paused, profile?.eligibility.blocks(today) == nil,
           let journey = SkinJourney(plans: started, records: checks.map(\.record), tonight: today),
           let week = journey.pendingReview(skipped: plans.first?.skippedSkinWeek) {
            SectionTitle("Tu piel")
            SkinReviewCard(journey: journey, week: week) { sheet = .skin(week: week) }
        }
    }

    @ViewBuilder private var todayCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            if isPastMidnight {
                Text("Hasta las \(LocalDay.nightCutoffHour):00 sigue contando la noche del \(weekday(today)).")
                    .font(brand.font(.footnote)).foregroundStyle(brand.inkSecondary)
            }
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
                if let rule = violation(s.recipe) {
                    Text(rule.description).font(brand.font(.callout)).foregroundStyle(brand.coralDeep)
                }
                LaterNotice()
                Button("Empezar sesión") { sessionToPlay = PlayableSession(s) }
                    .buttonStyle(.brandPrimary)
                    .disabled(violation(s.recipe) != nil)
                    .accessibilityIdentifier("today.start")
                Button("Ya la he hecho") { sessionToLog = s }
                    .buttonStyle(.brandSecondary)
                    .accessibilityIdentifier("today.alreadyDone")
                Button("Posponer") { sessionToPostpone = s }
                    .buttonStyle(.brandSecondary)
                    .accessibilityIdentifier("today.postpone")
            } else {
                if todaySession?.status == .skipped {
                    Text("Sesión aplazada").font(brand.font(.title2, weight: .semibold))
                    if let stored = plans.first, let undo = stored.postponeUndo, undo.day == today {
                        PostponedNotice(stored: stored, undo: undo)
                    } else {
                        Text("Puedes ver los próximos días en el calendario.")
                            .font(brand.font(.callout)).foregroundStyle(brand.inkSecondary)
                    }
                } else {
                    Text("Hoy descansas").font(brand.font(.title2, weight: .semibold))
                }
                Text("Si quieres, puedes hacer 4 minutos de COOL.").font(brand.font(.callout))
                Button("Hacer COOL") { sessionToPlay = PlayableSession(recipe: .coolOnly) }
                    .buttonStyle(.brandSecondary)
                    .disabled(profile?.eligibility.blocks(today) != nil)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(brand.surfaceMuted)
    }

    /// Sesión a medias: se retoma donde se quedó o se registra con lo que se haya hecho.
    private func openCard(_ open: SessionSnapshot) -> some View {
        let recipe = open.player.recipe
        let applied = open.appliedBlocks(at: .now)
        let finished = open.updated(at: .now).player.phase == .finished
        let minutes = (applied.reduce(0) { $0 + $1.seconds } + 30) / 60
        return VStack(alignment: .leading, spacing: 12) {
            Text(finished ? "Falta registrar la sesión" : "Sesión a medias")
                .font(brand.font(.title2, weight: .semibold))
            Text("\(recipe.name): \(minutes) de \(recipe.totalSeconds / 60) minutos hechos.")
                .font(brand.font(.callout)).foregroundStyle(brand.inkSecondary)
            if !finished, open.canResume(at: .now) {
                Button("Seguir donde lo dejé") { sessionToPlay = PlayableSession(open) }
                    .buttonStyle(.brandPrimary)
                    .accessibilityIdentifier("today.resume")
                Button("Terminar aquí y registrarla") { sessionToPlay = PlayableSession(open, finishing: true) }
                    .buttonStyle(.brandSecondary)
            } else {
                Button("Registrarla") { sessionToPlay = PlayableSession(open, finishing: true) }
                    .buttonStyle(.brandPrimary)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(brand.surfaceMuted)
    }

    /// Sesiones de los últimos días que se quedaron sin hacer: se puede recuperar una esta noche.
    private var missedCard: some View {
        let rule = missed.first.flatMap { violation($0.recipe) }
        return VStack(alignment: .leading, spacing: 12) {
            if let rule {
                Text("Ahora no puedes recuperar una sesión. \(rule.description)")
                    .font(brand.font(.callout)).foregroundStyle(brand.inkSecondary)
            } else {
                Text("Puedes hacer una ahora. Sustituye a lo que toca esta noche y mañana será solo COOL o descanso.")
                    .font(brand.font(.callout)).foregroundStyle(brand.inkSecondary)
            }
            ForEach(missed) { s in
                HStack {
                    VStack(alignment: .leading) {
                        Text(s.recipe.name).font(brand.font(.headline, weight: .semibold))
                        Text(s.day.date().formatted(.dateTime.weekday(.wide).day().month(.wide)))
                            .font(brand.font(.footnote)).foregroundStyle(brand.inkSecondary)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 10) {
                        if rule == nil {
                            Button("Hacer ahora") { sessionToPlay = PlayableSession(s) }
                                .accessibilityLabel("Hacer ahora la \(s.recipe.name) del \(weekday(s.day))")
                        }
                        Button("Ya la hice") { sessionToLog = s }
                            .accessibilityLabel("Ya hice la \(s.recipe.name) del \(weekday(s.day))")
                    }
                    .font(brand.font(.callout, weight: .semibold))
                    .foregroundStyle(brand.coral)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(brand.surfaceMuted)
    }

    private func weekday(_ day: LocalDay) -> String {
        day.date().formatted(.dateTime.weekday(.wide))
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

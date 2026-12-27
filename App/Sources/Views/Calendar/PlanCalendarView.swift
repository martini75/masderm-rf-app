import SwiftUI
import SwiftData
import Brand
import PlanEngine
import SessionPlayer

/// Vista mensual con código de color por tipo de día, racha y cumplimiento sin culpabilizar.
struct PlanCalendarView: View {
    @Environment(\.brand) private var brand
    @Environment(\.modelContext) private var context
    @Query(sort: \StoredPlan.createdAt, order: .reverse) private var plans: [StoredPlan]
    @Query private var profiles: [UserProfile]
    @Query private var logs: [SessionLog]
    @Query private var openSessions: [OpenSession]
    @State private var sessionToPlay: PlayableSession?
    @State private var sessionToLog: ScheduledSession?
    @State private var sessionToPostpone: ScheduledSession?
    @State private var monthOffset = 0
    @State private var selected: LocalDay?
    @State private var showTemplates = false

    private var plan: Plan? { plans.first?.plan }
    /// Días de tratamiento de la usuaria (lunes, miércoles y viernes si no ha elegido otros).
    private var sessionDays: Set<Int> {
        let days = Set(profiles.first?.preferredWeekdays ?? [])
        return SessionWeekdays.isValid(days) ? days : SessionWeekdays.standard
    }
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if let plan {
                        HStack {
                            SectionTitle(PlanTemplate.template(plan.templateID).name)
                            if plan.isDraft { BrandTag("Borrador") }
                            Spacer()
                            NavigationLink("Ver plan") {
                                PlanDetailView(template: PlanTemplate.template(plan.templateID), sessionDays: sessionDays)
                            }
                                .font(brand.font(.footnote, weight: .semibold))
                                .foregroundStyle(brand.coral)
                        }
                        if plan.isDraft {
                            Text("Falta la asignación exacta por día del manual. De momento: Sesión A y B en noches alternas y COOL el resto.")
                                .font(brand.font(.footnote)).foregroundStyle(brand.inkSecondary)
                        }
                        stats(plan)
                    }
                    monthHeader
                    weekdayHeader
                    LazyVGrid(columns: columns, spacing: 4) {
                        ForEach(Array(monthCells.enumerated()), id: \.offset) { dayCell($0.element) }
                    }
                    DayKindLegend()
                    if let selected, let plan { dayDetail(selected, plan) }
                    if let stored = plans.first, let undo = stored.postponeUndo {
                        PostponedNotice(stored: stored, undo: undo)
                            .padding(14).background(brand.surfaceMuted)
                    }
                    if let plan, plan.templateID != .coolOnly, profiles.first != nil {
                        SectionTitle("Días de tratamiento")
                        // Cierre explícito: pasar `changeDays` como referencia hace fallar al compilador de Xcode 26.3.
                        SessionDaysPicker(days: Binding(get: { sessionDays }, set: { days in changeDays(days) }))
                    }
                    Button("Cambiar de plan") { showTemplates = true }
                        .buttonStyle(.brandSecondary)
                        .accessibilityIdentifier("calendar.changePlan")
                }
                .padding(20)
            }
            .navigationTitle("Calendario")
            .sheet(isPresented: $showTemplates) { templatePicker }
            .fullScreenCover(item: $sessionToPlay) { session in
                GuidedSessionView(session)
            }
            .sheet(item: $sessionToLog) { PastSessionForm(session: $0) }
            .sheet(item: $sessionToPostpone) { session in
                if let stored = plans.first {
                    PostponeSheet(session: session, stored: stored, eligibility: profiles.first?.eligibility ?? .init())
                }
            }
        }
    }

    private func stats(_ plan: Plan) -> some View {
        let today = LocalDay.tonight
        // Una sesión pospuesta no cuenta como fallo: cuenta la noche a la que se ha movido.
        let past = plan.sessions.filter { $0.day < today && $0.recipe.isFullSession && $0.status != .skipped }
        let done = past.filter { $0.status == .done }.count
        let pct = past.isEmpty ? 100 : done * 100 / past.count
        return HStack(spacing: 12) {
            statBox("\(streak(plan))", "racha de sesiones")
            statBox("\(pct) %", "del plan cumplido")
        }
    }

    private func streak(_ plan: Plan) -> Int {
        var count = 0
        for s in plan.sessions.filter({ $0.recipe.isFullSession && $0.day < LocalDay.tonight && $0.status != .skipped }).reversed() {
            if s.status == .done { count += 1 } else { break }
        }
        return count
    }

    private func statBox(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading) {
            Text(value).font(brand.font(.title, weight: .light))
            Text(label).font(brand.font(.caption)).foregroundStyle(brand.inkSecondary)
        }
        .padding(12).frame(maxWidth: .infinity, alignment: .leading).background(brand.surfaceMuted)
    }

    // MARK: Mes

    private var monthStart: Date {
        let cal = Calendar.current
        let base = cal.date(from: cal.dateComponents([.year, .month], from: .now))!
        return cal.date(byAdding: .month, value: monthOffset, to: base)!
    }

    private var monthHeader: some View {
        HStack {
            Button { monthOffset -= 1 } label: { Image(systemName: "chevron.left") }
            Spacer()
            Text(monthStart.formatted(.dateTime.month(.wide).year()).capitalized).font(brand.font(.headline))
            Spacer()
            Button { monthOffset += 1 } label: { Image(systemName: "chevron.right") }
                .accessibilityIdentifier("calendar.nextMonth")
        }
        .foregroundStyle(brand.ink)
    }

    private var weekdayHeader: some View {
        HStack {
            ForEach(["L", "M", "X", "J", "V", "S", "D"], id: \.self) {
                Text($0).font(brand.font(.caption)).foregroundStyle(brand.inkSecondary).frame(maxWidth: .infinity)
            }
        }
    }

    /// Celdas del mes empezando en lunes (nil = hueco).
    private var monthCells: [LocalDay?] {
        let first = LocalDay(monthStart)
        let days = Calendar.current.range(of: .day, in: .month, for: monthStart)!.count
        let lead = first.isoWeekday - 1
        return Array(repeating: nil, count: lead) + (0..<days).map { first.adding(days: $0) }
    }

    @ViewBuilder private func dayCell(_ day: LocalDay?) -> some View {
        if let day {
            let s = plan?.session(on: day)
            let isToday = day == LocalDay.tonight
            Button { selected = day } label: {
                Text("\(Calendar.current.component(.day, from: day.date()))")
                    .font(brand.font(.callout, weight: isToday ? .bold : .regular))
                    .frame(maxWidth: .infinity, minHeight: 40)
                    .foregroundStyle(foreground(s))
                    .background(background(s))
                    .overlay(isToday ? Rectangle().stroke(brand.ink, lineWidth: 1) : nil)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(day.date().formatted(date: .complete, time: .omitted)): \(s?.recipe.name ?? "descanso")")
            .accessibilityIdentifier(day > .tonight && s?.status == .planned && s?.recipe.isFullSession == true
                                     ? "calendar.session" : "calendar.day")
        } else {
            Color.clear.frame(minHeight: 40)
        }
    }

    private func background(_ s: ScheduledSession?) -> Color {
        guard let s else { return .clear }
        switch s.status {
        case .done: return brand.ink
        case .skipped: return brand.inkSecondary.opacity(0.3)
        case .planned: return s.recipe.isFullSession ? brand.coral : brand.coralSoft.opacity(0.35)
        }
    }

    private func foreground(_ s: ScheduledSession?) -> Color {
        guard let s else { return brand.ink }
        return (s.status == .done || (s.status == .planned && s.recipe.isFullSession)) ? .white : brand.ink
    }

    @ViewBuilder private func dayDetail(_ day: LocalDay, _ plan: Plan) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(day.date().formatted(date: .complete, time: .omitted).capitalized).font(brand.font(.headline))
            if let s = plan.session(on: day) {
                Text(s.recipe.name).font(brand.font(.body, weight: .semibold))
                Text(s.recipe.functionsSummary).font(brand.font(.callout)).foregroundStyle(brand.inkSecondary)
                if s.status == .skipped {
                    Text("Aplazada").font(brand.font(.footnote)).foregroundStyle(brand.inkSecondary)
                }
                if s.status == .planned, day == LocalDay.tonight { LaterNotice() }
                if s.status == .planned, day == LocalDay.tonight || (day > .tonight && s.recipe.isFullSession),
                   openSessions.first?.snapshot?.planDay != day {
                    Button("Posponer") { sessionToPostpone = s }
                        .buttonStyle(.brandSecondary)
                        .accessibilityIdentifier("calendar.postpone")
                }
                if s.status == .planned, day < LocalDay.tonight, s.recipe.isFullSession { catchUp(s) }
            } else {
                Text("Descanso").font(brand.font(.callout))
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).background(brand.surfaceMuted)
    }

    /// Recuperar una sesión que se quedó sin hacer, si las reglas del manual lo permiten esta noche.
    @ViewBuilder private func catchUp(_ s: ScheduledSession) -> some View {
        let open = openSessions.first?.snapshot
        let performed = logs.map(\.performed) + (open.map { [$0.performed(at: .now)] } ?? [])
        if open?.planDay == s.day {
            Text("La tienes a medias. Puedes retomarla o registrarla en la pestaña Hoy.")
                .font(brand.font(.footnote)).foregroundStyle(brand.inkSecondary)
        } else if let rule = RuleValidator.blocksPerforming(s.recipe, on: .tonight, performed: performed,
                                                     eligibility: profiles.first?.eligibility ?? .init()) {
            Text("Ahora no puedes recuperarla. \(rule.description)")
                .font(brand.font(.footnote)).foregroundStyle(brand.inkSecondary)
        } else {
            Button("Hacer esta sesión ahora") { sessionToPlay = PlayableSession(s) }
                .buttonStyle(.brandPrimary)
        }
        if open?.planDay != s.day {
            Button("Ya la hice") { sessionToLog = s }.buttonStyle(.brandSecondary)
        }
    }

    /// Cambia los días de tratamiento: lo hecho se queda y el resto del plan se rehace desde hoy.
    private func changeDays(_ days: Set<Int>) {
        guard days != sessionDays, let profile = profiles.first else { return }
        profile.preferredWeekdays = days.sorted()
        if let stored = plans.first, let plan = stored.plan {
            stored.plan = PlanEngine.changeWeekdays(days, in: plan, from: .tonight, eligibility: profile.eligibility)
        }
        try? context.save()
    }

    private var templatePicker: some View {
        NavigationStack {
            let started = plans.compactMap(\.plan)
            List(PlanTemplate.all) { t in
                let progress = PlanProgress(of: t.id, in: started)
                NavigationLink {
                    PlanDetailView(template: t, chooseTitle: progress.remainingWeeks == nil ? "Empezar este plan" : "Continuar este plan", sessionDays: sessionDays) { days in
                        let profile = profiles.first
                        if t.id != .coolOnly { profile?.preferredWeekdays = days.sorted() }
                        let new = PlanEngine.generate(PlanRequest(
                            template: t.id, start: .tonight, weeks: progress.remainingWeeks,
                            weekdays: profile.map { Set($0.preferredWeekdays) },
                            eligibility: profile?.eligibility ?? .init()))
                        context.insert(StoredPlan(plan: new))
                        try? context.save()
                        showTemplates = false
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
}

import SwiftUI
import SwiftData
import UIKit
import Brand
import PlanEngine
import Reminders

/// «Posponer»: más tarde esta noche, a la noche siguiente, al próximo día que toca o a la noche que se elija.
struct PostponeSheet: View {
    @Environment(\.brand) private var brand
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    let session: ScheduledSession
    let stored: StoredPlan
    let eligibility: Eligibility
    /// Noches a las que se puede mover sin romper el descanso.
    private let nights: [LocalDay]
    private let nextNight: LocalDay?

    @State private var time: Date
    @State private var notificationsBlocked = false

    init(session: ScheduledSession, stored: StoredPlan, eligibility: Eligibility) {
        self.session = session
        self.stored = stored
        self.eligibility = eligibility
        let plan = stored.plan
        nights = plan.map { PlanEngine.postponeNights(for: session.day, in: $0, eligibility: eligibility) } ?? []
        nextNight = plan.flatMap { PlanEngine.nextNight(afterSkipping: session.day, in: $0, eligibility: eligibility) }
        _time = State(initialValue: LaterTonight.suggestion(now: .now))
    }

    private var isTonight: Bool { session.day == .tonight }
    private var following: LocalDay { session.day.adding(days: 1) }

    /// La hora elegida, si todavía es de esta noche.
    private var chosenTime: Date? {
        let c = Calendar.current.dateComponents([.hour, .minute], from: time)
        return LaterTonight.date(hour: c.hour ?? 0, minute: c.minute ?? 0, now: .now)
    }

    var body: some View {
        NavigationStack {
            Form {
                if isTonight { laterSection }
                if session.recipe.isFullSession { otherDaySection }
            }
            .navigationTitle("Posponer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
            }
            // También al volver de los ajustes.
            .task(id: scenePhase) {
                notificationsBlocked = await NotificationService.shared.authorizationStatus() == .denied
            }
        }
    }

    private var laterSection: some View {
        Section {
            DatePicker("Hora", selection: $time, displayedComponents: .hourAndMinute)
            if notificationsBlocked {
                Text("No podemos avisarte: las notificaciones de la app están desactivadas. Puedes hacer la sesión más tarde igualmente.")
                    .font(brand.font(.footnote)).foregroundStyle(brand.coralDeep)
                Button("Abrir los ajustes") {
                    if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                }
            } else {
                Button("Avisarme a esa hora") { remindLater() }
                    .disabled(chosenTime == nil)
                    .accessibilityIdentifier("postpone.later")
            }
        } header: {
            Text("Más tarde hoy")
        } footer: {
            Text(chosenTime == nil
                 ? "Elige una hora que no haya pasado, hasta las 0\(LocalDay.nightCutoffHour):00."
                 : "Hasta las 0\(LocalDay.nightCutoffHour):00 cuenta como esta noche. El plan no cambia.")
        }
    }

    private var otherDaySection: some View {
        Section {
            dayRow(session.day == LocalDay(.now) ? "A mañana" : "A la noche siguiente",
                   nights.contains(following) ? following : nil)
                .accessibilityIdentifier("postpone.tomorrow")
            dayRow("Al próximo día que toca", nextNight)
                .accessibilityIdentifier("postpone.next")
            NavigationLink("Elegir otro día") {
                PostponeNightPicker(from: session.day, nights: nights) { move(to: $0) }
            }
            .disabled(nights.isEmpty)
            .accessibilityIdentifier("postpone.pick")
        } header: {
            Text("Otro día")
        } footer: {
            Text("Las sesiones completas van en noches alternas. Si otra queda pegada a esta, también se mueve.")
        }
    }

    private func dayRow(_ title: String, _ night: LocalDay?) -> some View {
        Button { if let night { move(to: night) } } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(night?.longText.capitalizedFirst ?? "No cabe en el plan")
                    .font(brand.font(.footnote)).foregroundStyle(brand.inkSecondary)
            }
        }
        .disabled(night == nil)
    }

    private func move(to night: LocalDay) {
        stored.postpone(session.day, to: night, eligibility: eligibility)
        try? context.save()
        dismiss()
    }

    private func remindLater() {
        guard let date = chosenTime else { return }
        Task {
            if await LaterReminder.shared.schedule(session, at: date) {
                dismiss()
            } else {
                notificationsBlocked = true
            }
        }
    }
}

/// Las próximas semanas: solo se pueden tocar las noches que respetan el descanso.
private struct PostponeNightPicker: View {
    @Environment(\.brand) private var brand
    let from: LocalDay
    let nights: [LocalDay]
    let choose: (LocalDay) -> Void

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)
    /// Semanas enteras, de lunes a domingo, hasta la última noche posible.
    private var days: [LocalDay] {
        let monday = from.adding(days: 1 - from.isoWeekday)
        let last = nights.last ?? from
        return (0...(monday.days(to: last) + 7 - last.isoWeekday)).map { monday.adding(days: $0) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Toca la noche que prefieras. Las que están en gris no dejan una noche de descanso o son anteriores a esta sesión.")
                    .font(brand.font(.callout)).foregroundStyle(brand.inkSecondary)
                LazyVGrid(columns: columns, spacing: 4) {
                    ForEach(Array(["L", "M", "X", "J", "V", "S", "D"].enumerated()), id: \.offset) {
                        Text($0.element).font(brand.font(.caption)).foregroundStyle(brand.inkSecondary)
                    }
                    ForEach(days, id: \.self) { cell($0) }
                }
            }
            .padding(20)
        }
        .navigationTitle("Elegir otro día")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func cell(_ day: LocalDay) -> some View {
        let date = day.date()
        let enabled = nights.contains(day)
        let number = Calendar.current.component(.day, from: date)
        return Button { choose(day) } label: {
            VStack(spacing: 0) {
                Text("\(number)").font(brand.font(.callout, weight: enabled ? .semibold : .regular))
                if number == 1 || day == days.first {
                    Text(date.formatted(.dateTime.month(.abbreviated))).font(brand.font(.caption2))
                }
            }
            .frame(maxWidth: .infinity, minHeight: 48)
            .foregroundStyle(enabled ? .white : brand.inkSecondary.opacity(0.6))
            .background(enabled ? brand.coral : .clear)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(day.longText)
        .accessibilityIdentifier(enabled ? "postpone.night" : "postpone.unavailable")
    }
}

/// Confirma a qué noche se ha movido la sesión y permite deshacerlo.
struct PostponedNotice: View {
    @Environment(\.brand) private var brand
    @Environment(\.modelContext) private var context
    let stored: StoredPlan
    let undo: PostponeUndo

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("La sesión del \(undo.day.longText) pasa al \(undo.target.longText).")
                .font(brand.font(.callout))
            if undo.losesSession {
                Text("La última sesión del plan ya no cabe antes de que termine.")
                    .font(brand.font(.footnote)).foregroundStyle(brand.inkSecondary)
            }
            Button("Deshacer") {
                stored.undoPostpone()
                try? context.save()
            }
            .font(brand.font(.callout, weight: .semibold))
            .foregroundStyle(brand.coral)
            .accessibilityIdentifier("postpone.undo")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// «Te avisaremos a las 23:00», con la opción de quitarlo.
struct LaterNotice: View {
    @Environment(\.brand) private var brand
    private let later = LaterReminder.shared

    var body: some View {
        if let date = later.fireDate, date > .now {
            HStack {
                Label("Te avisaremos a las \(date.formatted(date: .omitted, time: .shortened))", systemImage: "bell")
                    .font(brand.font(.callout))
                Spacer()
                Button("Deshacer") { Task { await later.cancel() } }
                    .font(brand.font(.callout, weight: .semibold))
                    .foregroundStyle(brand.coral)
                    .accessibilityLabel("Quitar el aviso")
            }
        }
    }
}

extension LocalDay {
    /// «lunes, 21 de diciembre».
    var longText: String { date().formatted(.dateTime.weekday(.wide).day().month(.wide)) }
}

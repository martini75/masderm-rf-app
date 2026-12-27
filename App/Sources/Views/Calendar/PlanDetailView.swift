import SwiftUI
import Brand
import DeviceKnowledge
import PlanEngine

/// Ficha de un plan: para qué sirve cada función («Prioridad») y la rutina de la semana.
/// Se abre al tocar un plan, antes de elegirlo. Si se puede elegir, deja cambiar los días de tratamiento.
struct PlanDetailView: View {
    @Environment(\.brand) private var brand
    let template: PlanTemplate
    var chooseTitle = "Elegir este plan"
    /// Días de tratamiento con los que se enseña la rutina.
    @State private var sessionDays: Set<Int>
    private let onChoose: ((Set<Int>) -> Void)?

    private let weekdayNames = SessionDaysText.weekdayNames

    init(template: PlanTemplate, chooseTitle: String = "Elegir este plan",
         sessionDays: Set<Int> = SessionWeekdays.standard, onChoose: ((Set<Int>) -> Void)? = nil) {
        self.template = template
        self.chooseTitle = chooseTitle
        _sessionDays = State(initialValue: SessionWeekdays.isValid(sessionDays) ? sessionDays : SessionWeekdays.standard)
        self.onChoose = onChoose
    }

    /// Solo COOL no tiene días de tratamiento que elegir.
    private var hasSessionDays: Bool { template.id != .coolOnly }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text(template.summary).font(brand.font(.body))
                if let note = template.note {
                    Label(note, systemImage: "info.circle")
                        .font(brand.font(.callout)).foregroundStyle(brand.inkSecondary)
                }

                if !template.focus.isEmpty {
                    SectionTitle("Prioridad")
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(template.focus, id: \.function) { f in
                            HStack(alignment: .firstTextBaseline, spacing: 10) {
                                Text(f.function.displayName)
                                    .font(brand.font(.callout, weight: .semibold))
                                    .foregroundStyle(brand.coral)
                                    .frame(width: 64, alignment: .leading)
                                Text(f.benefit).font(brand.font(.callout))
                            }
                        }
                    }
                }

                SectionTitle("Rutina")
                if onChoose != nil, hasSessionDays {
                    SessionDaysPicker(days: $sessionDays)
                }
                if template.weeklyRoutine.isEmpty {
                    rotationSummary
                } else {
                    ForEach(Array(template.weeklyRoutine.enumerated()), id: \.offset) { index, week in
                        VStack(alignment: .leading, spacing: 8) {
                            if let title = week.title {
                                Text(title).font(brand.font(.headline, weight: .semibold))
                            }
                            ForEach(1...7, id: \.self) { weekday in
                                dayRow(weekdayNames[weekday - 1],
                                       template.routineDay(week: index, weekday: weekday, sessionDays: sessionDays) ?? .rest)
                            }
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(brand.surfaceMuted)
                    }
                }
                Text("Cada función dura 4 minutos. Si un día no puedes, la app recoloca la sesión respetando el descanso.")
                    .font(brand.font(.footnote)).foregroundStyle(brand.inkSecondary)

                if let weeks = template.recommendedWeeks {
                    Label("Para obtener mejores resultados, mantén este plan entre \(weeks.lowerBound) y \(weeks.upperBound) semanas.",
                          systemImage: "calendar.badge.clock")
                        .font(brand.font(.callout, weight: .semibold))
                        .foregroundStyle(brand.ink)
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(brand.coral.opacity(0.08))
                }

                if let onChoose {
                    Button(chooseTitle) { onChoose(sessionDays) }
                        .buttonStyle(.brandPrimary)
                        .accessibilityIdentifier("plan.choose")
                }
            }
            .padding(20)
        }
        .navigationTitle(template.name)
    }

    private func dayRow(_ name: String, _ day: PlanDay) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(name).font(brand.font(.callout)).frame(width: 92, alignment: .leading)
            switch day {
            case .session(let recipe):
                Text(recipe.blocks.map(\.function.displayName).joined(separator: " + "))
                    .font(brand.font(.callout, weight: .semibold))
            case .cool:
                Text("Solo COOL").font(brand.font(.callout)).foregroundStyle(brand.inkSecondary)
            case .rest:
                Text("Descanso").font(brand.font(.callout)).foregroundStyle(brand.inkSecondary)
            }
        }
    }

    @ViewBuilder private var rotationSummary: some View {
        let days = (onChoose != nil && hasSessionDays ? sessionDays : template.defaultWeekdays)
            .sorted().map { weekdayNames[$0 - 1].lowercased() }
        VStack(alignment: .leading, spacing: 8) {
            ForEach(template.rotation) { r in
                Text("\(r.name): \(r.blocks.map(\.function.displayName).joined(separator: " + "))")
                    .font(brand.font(.callout, weight: .semibold))
            }
            if template.id == .official {
                Text("Semanas impares: Sesión A \(SessionDaysText.list(sessionDays)). Semanas pares: Sesión B esos mismos días.")
                    .font(brand.font(.callout))
            } else if template.rotation.count > 1 {
                Text("Se alternan en noches alternas.").font(brand.font(.callout))
            }
            if !days.isEmpty, template.id != .official {
                Text("Días: \(days.joined(separator: ", ")).").font(brand.font(.callout))
            }
            if template.coolOnOtherDays {
                Text(template.rotation.isEmpty ? "COOL todos los días." : "El resto de días, solo COOL o descanso.")
                    .font(brand.font(.callout)).foregroundStyle(brand.inkSecondary)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(brand.surfaceMuted)
    }
}

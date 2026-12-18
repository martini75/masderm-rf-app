import SwiftUI
import Brand
import DeviceKnowledge
import PlanEngine

/// Ficha de un plan: para qué sirve cada función («Prioridad») y la rutina de la semana.
/// Se abre al tocar un plan, antes de elegirlo.
struct PlanDetailView: View {
    @Environment(\.brand) private var brand
    let template: PlanTemplate
    var chooseTitle = "Elegir este plan"
    var onChoose: (() -> Void)?

    private let weekdayNames = ["Lunes", "Martes", "Miércoles", "Jueves", "Viernes", "Sábado", "Domingo"]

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
                if template.weeklyRoutine.isEmpty {
                    rotationSummary
                } else {
                    ForEach(Array(template.weeklyRoutine.enumerated()), id: \.offset) { _, week in
                        VStack(alignment: .leading, spacing: 8) {
                            if let title = week.title {
                                Text(title).font(brand.font(.headline, weight: .semibold))
                            }
                            ForEach(1...7, id: \.self) { weekday in
                                dayRow(weekdayNames[weekday - 1], week.days[weekday] ?? (template.coolOnOtherDays ? .cool : .rest))
                            }
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(brand.surfaceMuted)
                    }
                }
                Text("Cada función dura 4 minutos. Si un día no puedes, la app recoloca la sesión respetando el descanso.")
                    .font(brand.font(.footnote)).foregroundStyle(brand.inkSecondary)

                if let onChoose {
                    Button(chooseTitle, action: onChoose).buttonStyle(.brandPrimary)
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
        let days = template.defaultWeekdays.sorted().map { weekdayNames[$0 - 1].lowercased() }
        VStack(alignment: .leading, spacing: 8) {
            ForEach(template.rotation) { r in
                Text("\(r.name): \(r.blocks.map(\.function.displayName).joined(separator: " + "))")
                    .font(brand.font(.callout, weight: .semibold))
            }
            if template.id == .official {
                Text("Semanas 1 y 3: Sesión A lunes, miércoles y viernes. Semanas 2 y 4: Sesión B esos mismos días.")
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

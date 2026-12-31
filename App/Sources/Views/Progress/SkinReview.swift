import SwiftUI
import SwiftData
import Brand
import PlanEngine

extension SkinScale {
    var title: String {
        switch self {
        case .firmness: "Firmeza"
        case .wrinkles: "Líneas de expresión"
        case .oval: "Óvalo facial"
        case .eyeContour: "Contorno de ojos"
        case .radiance: "Luminosidad"
        }
    }

    /// Qué significan el 1 y el 5.
    var ends: (low: String, high: String) {
        switch self {
        case .firmness: ("Poco firme", "Muy firme")
        case .wrinkles: ("Muy marcadas", "Apenas se ven")
        case .oval: ("Poco definido", "Muy definido")
        case .eyeContour: ("Cansado", "Descansado")
        case .radiance: ("Apagada", "Muy luminosa")
        }
    }

    /// Describe lo que ha marcado la usuaria, sin decir a qué se debe.
    func changeText(from before: Int, to now: Int, since: String) -> String {
        let (same, better, worse) = switch self {
        case .firmness: ("La ves igual", "La ves más firme", "La ves menos firme")
        case .wrinkles: ("Las ves igual", "Las ves menos marcadas", "Las ves más marcadas")
        case .oval: ("Lo ves igual", "Lo ves más definido", "Lo ves menos definido")
        case .eyeContour: ("Lo ves igual", "Lo ves más descansado", "Lo ves más cansado")
        case .radiance: ("La ves igual", "La ves más luminosa", "La ves menos luminosa")
        }
        return "\(now == before ? same : now > before ? better : worse) que \(since)."
    }
}

private let perceptionNote = "Es tu percepción, no un diagnóstico."

/// Las dos preguntas del plan. No hay ninguna respuesta puesta: así no se guarda un 3 sin querer.
struct SkinCheckForm: View {
    @Environment(\.brand) private var brand
    @Environment(\.modelContext) private var context
    let journey: SkinJourney
    let onSave: () -> Void
    @State private var scores: [SkinScale: Int] = [:]

    private var intro: String? {
        let weeks = journey.template.skinReviewWeeks.filter { $0 > journey.completedWeeks }.map(String.init)
        guard let last = weeks.last else { return nil }
        let list = weeks.count == 1 ? "la semana \(last)" : "las semanas \(weeks.dropLast().joined(separator: ", ")) y \(last)"
        return "Te lo volveremos a preguntar en \(list) para que puedas comparar."
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("¿Cómo ves hoy tu piel?").font(brand.font(.largeTitle, weight: .light))
                if let intro {
                    Text(intro).font(brand.font(.callout)).foregroundStyle(brand.inkSecondary)
                }
                ForEach(journey.template.skinScales) { scaleCard($0) }
                Button("Guardar") { save() }
                    .buttonStyle(.brandPrimary)
                    .disabled(scores.count < journey.template.skinScales.count)
                    .accessibilityIdentifier("skin.save")
                Text(perceptionNote).font(brand.font(.footnote)).foregroundStyle(brand.inkSecondary)
            }
            .padding(20)
        }
        .background(brand.surface)
    }

    private func scaleCard(_ scale: SkinScale) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(scale.title).font(brand.font(.headline, weight: .semibold))
            HStack(spacing: 8) {
                ForEach(1...5, id: \.self) { value in
                    let selected = scores[scale] == value
                    Button { scores[scale] = value } label: {
                        Text("\(value)")
                            .font(brand.font(.headline, weight: selected ? .semibold : .regular))
                            .foregroundStyle(selected ? .white : brand.ink)
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .background(selected ? brand.coral : brand.surface)
                            .overlay(RoundedRectangle(cornerRadius: brand.radius)
                                .stroke(selected ? brand.coral : brand.inkSecondary.opacity(0.4), lineWidth: 1))
                            .clipShape(RoundedRectangle(cornerRadius: brand.radius))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(scale.title), \(value) de 5. 1 es \(scale.ends.low.lowercased()) y 5, \(scale.ends.high.lowercased())")
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    .accessibilityIdentifier("skin.\(scale.rawValue).\(value)")
                }
            }
            HStack {
                Text(scale.ends.low)
                Spacer()
                Text(scale.ends.high)
            }
            .font(brand.font(.footnote)).foregroundStyle(brand.inkSecondary)
            .accessibilityHidden(true)
        }
        .padding(16)
        .background(brand.surfaceMuted)
    }

    private func save() {
        context.insert(SkinCheck(scores: scores))
        try? context.save()
        onSave()
    }
}

/// «Antes y ahora» de cada pregunta del plan. Con un solo registro enseña solo ese.
struct SkinComparison: View {
    @Environment(\.brand) private var brand
    let journey: SkinJourney
    var showsText = true

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            ForEach(journey.changes) { change in
                VStack(alignment: .leading, spacing: 10) {
                    Text(change.scale.title).font(brand.font(.headline, weight: .semibold))
                    if let before = change.before {
                        meter(beforeLabel, before, isNow: false)
                    }
                    meter(nowLabel, change.now, isNow: true)
                    if showsText, let before = change.before {
                        Text(change.scale.changeText(from: before, to: change.now,
                                                     since: journey.baselineIsDayOne ? "el primer día" : "en tu primer registro"))
                            .font(brand.font(.subheadline)).foregroundStyle(brand.inkSecondary)
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(brand.surfaceMuted)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("skin.change.\(change.scale.rawValue)")
            }
            if journey.changes.contains(where: { $0.now < ($0.before ?? 0) }) {
                Text("La piel cambia de un día a otro por muchos motivos. Si notas molestias, deja de usar el aparato y consulta con un especialista.")
                    .font(brand.font(.footnote)).foregroundStyle(brand.inkSecondary)
            }
            Text(perceptionNote).font(brand.font(.footnote)).foregroundStyle(brand.inkSecondary)
        }
    }

    private var beforeLabel: String { journey.baselineIsDayOne ? "Día 1" : shortDate(journey.baseline?.day) }
    private var nowLabel: String { journey.latest?.day == .tonight ? "Hoy" : shortDate(journey.latest?.day) }

    private func shortDate(_ day: LocalDay?) -> String {
        day.map { $0.date().formatted(.dateTime.day().month(.abbreviated)) } ?? ""
    }

    private func meter(_ label: String, _ value: Int, isNow: Bool) -> some View {
        HStack(spacing: 8) {
            Text(label)
                .font(brand.font(.subheadline, weight: isNow ? .semibold : .regular))
                .foregroundStyle(isNow ? brand.ink : brand.inkSecondary)
                .frame(minWidth: 62, alignment: .leading)
            HStack(spacing: 3) {
                ForEach(1...5, id: \.self) { i in
                    Rectangle()
                        .fill(isNow ? (i <= value ? brand.coral : brand.coralSoft.opacity(0.3))
                                    : brand.inkSecondary.opacity(i <= value ? 0.75 : 0.2))
                        .frame(height: 12)
                }
            }
            .accessibilityHidden(true)
            Text("\(value) de 5").font(brand.font(.subheadline, weight: .semibold)).fixedSize()
        }
    }
}

/// Resultado de una valoración: qué ha cambiado y lo que se lleva hecho del plan.
struct SkinResultView: View {
    @Environment(\.brand) private var brand
    let journey: SkinJourney
    let progress: PlanProgress

    private var title: String {
        guard journey.canCompare else { return "Tu primer registro" }
        return journey.baselineIsDayOne && journey.completedWeeks > 1
            ? "Tu piel, \(journey.completedWeeks) semanas después" : "Antes y ahora"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text(title).font(brand.font(.largeTitle, weight: .light))
                    .accessibilityIdentifier("skin.result")
                if !journey.canCompare {
                    Text(noComparison).font(brand.font(.callout)).foregroundStyle(brand.inkSecondary)
                }
                SkinComparison(journey: journey)
                SectionTitle("Lo que has hecho")
                StatRow {
                    StatBox(value: "\(progress.done)", label: "de \(progress.target) sesiones")
                    StatBox(value: "\(journey.completedWeeks)", label: "de \(journey.template.defaultWeeks) semanas")
                }
            }
            .padding(20)
        }
        .background(brand.surface)
    }

    private var noComparison: String {
        let next = journey.nextReviewWeek.map { "En la semana \($0) lo haremos con este registro." }
        return ["No tenemos tu punto de partida, así que aún no podemos comparar.", next].compactMap { $0 }.joined(separator: " ")
    }
}

/// Preguntas y, al guardar, el resultado. Se abre desde Hoy y desde Progreso.
struct SkinReviewSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query(sort: \StoredPlan.createdAt, order: .reverse) private var plans: [StoredPlan]
    @Query(sort: \SkinCheck.date) private var checks: [SkinCheck]
    /// Semana por la que se pregunta: 0 es el punto de partida. nil si se abre desde Progreso.
    var week: Int?
    @State var showsResult = false

    var body: some View {
        let started = plans.compactMap(\.plan)
        NavigationStack {
            Group {
                if let journey = SkinJourney(plans: started, records: checks.map(\.record), tonight: .tonight) {
                    if showsResult {
                        SkinResultView(journey: journey, progress: PlanProgress(of: journey.template.id, in: started))
                    } else {
                        SkinCheckForm(journey: journey) {
                            if (week ?? 0) > 0 { showsResult = true } else { dismiss() }
                        }
                    }
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    if showsResult {
                        Button("Cerrar") { dismiss() }
                    } else if let week {
                        Button("Ahora no") {
                            plans.first?.skippedSkinWeek = week
                            try? context.save()
                            dismiss()
                        }
                    } else {
                        Button("Cancelar") { dismiss() }
                    }
                }
            }
        }
    }
}

/// Invitación en Hoy a valorar la piel. No vuelve a salir hasta la siguiente semana de revisión si se dice «Ahora no».
struct SkinReviewCard: View {
    @Environment(\.brand) private var brand
    let journey: SkinJourney
    let week: Int
    let onOpen: () -> Void

    private var detail: String {
        if week == 0 { return "Valórala en dos toques. En las semanas 4, 8 y 12 podrás comparar." }
        if journey.baseline == nil { return "Valora tu piel en dos toques para poder comparar más adelante." }
        return "Valora tu piel en dos toques y compárala con la de antes."
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(week == 0 ? "¿Cómo ves hoy tu piel?" : "Han pasado \(journey.completedWeeks) semanas")
                .font(brand.font(.title2, weight: .semibold))
            Text(detail)
                .font(brand.font(.callout)).foregroundStyle(brand.inkSecondary)
            Button("Valorar mi piel") { onOpen() }
                .buttonStyle(.brandSecondary)
                .accessibilityIdentifier("today.skin")
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(brand.surfaceMuted)
    }
}

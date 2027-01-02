import SwiftUI
import SwiftData
import Brand
import DeviceKnowledge
import PlanEngine
import SessionPlayer

/// «Ya la he hecho»: apunta una sesión hecha sin el temporizador de la app.
struct PastSessionForm: View {
    @Environment(\.brand) private var brand
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query private var logs: [SessionLog]
    @Query private var openSessions: [OpenSession]
    let session: ScheduledSession

    @State private var night: LocalDay
    /// Posiciones de la receta que se han hecho.
    @State private var done: Set<Int>
    @State private var feedback: SessionFeedback
    @State private var note = ""

    init(session: ScheduledSession) {
        self.session = session
        _night = State(initialValue: session.day)
        _done = State(initialValue: Set(session.recipe.blocks.indices))
        _feedback = State(initialValue: SessionFeedback(level: session.recipe.usualLevel, comfort: 4))
    }

    /// Desde la noche que tocaba hasta la de hoy.
    private var nights: [LocalDay] {
        (0...max(0, session.day.days(to: .tonight))).map { session.day.adding(days: $0) }
    }
    private var alreadyLogged: Bool { 
        logs.contains { $0.performed.night == night }
            || openSessions.contains { $0.snapshot?.performed(at: .now).night == night }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(session.recipe.name) {
                    if nights.count > 1 {
                        Picker("Noche en que la hiciste", selection: $night) {
                            ForEach(nights, id: \.self) { day in
                                Text(day.date().formatted(.dateTime.weekday(.wide).day().month())).tag(day)
                            }
                        }
                    }
                    if alreadyLogged {
                        Text("Esa noche ya tiene una sesión registrada. El manual permite 1 al día.")
                            .font(brand.font(.footnote)).foregroundStyle(brand.coralDeep)
                    }
                }
                Section {
                    ForEach(Array(session.recipe.blocks.enumerated()), id: \.offset) { i, block in
                        Toggle(block.function.displayName, isOn: Binding(
                            get: { done.contains(i) },
                            set: { on in if on { done.insert(i) } else { done.remove(i) } }))
                    }
                } header: {
                    Text("Funciones que hiciste")
                } footer: {
                    Text("Marca también la que se quedó casi terminada. Cada una cuenta 4 minutos.")
                }
                FeedbackSection(feedback: $feedback, note: $note,
                                asksLevel: done.contains { session.recipe.blocks[$0].function.hasLevels })
                Section {
                    Button("Guardar") { save() }
                        .buttonStyle(.brandPrimary)
                        .disabled(done.isEmpty || alreadyLogged)
                        .accessibilityIdentifier("past.save")
                }
            }
            .navigationTitle("Ya la he hecho")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
            }
        }
    }

    private func save() {
        let blocks = done.sorted().map { i in
            AppliedBlock(function: session.recipe.blocks[i].function, seconds: session.recipe.blocks[i].seconds)
        }
        // La hora exacta no se sabe: las 21:00 caen siempre dentro de esa noche.
        let date = night == .tonight
            ? Date.now
            : Calendar.current.date(bySettingHour: 21, minute: 0, second: 0, of: night.date()) ?? night.date()
        SessionRecorder.record(session.recipe, blocks: blocks, date: date, planDay: session.day,
                               feedback: feedback, note: note, in: context)
        dismiss()
    }
}

/// Preguntas de después de la sesión (menos de 15 s). El nivel es lo que marcaba el aparato; la valoración,
/// lo que ha notado la usuaria. Van en apartados distintos, y la valoración sin números, para no confundirlos.
struct FeedbackSection: View {
    @Environment(\.brand) private var brand
    @Binding var feedback: SessionFeedback
    @Binding var note: String
    /// COOL no tiene niveles: si es lo único que se ha hecho, no se pregunta.
    let asksLevel: Bool

    private static let ratings: [(face: String, text: String)] = [
        ("😣", "Incómoda"), ("🙁", "Algo incómoda"), ("😐", "Normal"), ("🙂", "Agradable"), ("😊", "Muy agradable"),
    ]

    var body: some View {
        if asksLevel {
            Section {
                Stepper("Nivel \(feedback.level)", value: $feedback.level, in: DeviceSpec.levels)
                    .accessibilityIdentifier("feedback.level")
            } header: {
                Text("Nivel del aparato")
            } footer: {
                Text("El que has usado en la sesión, del 1 al 3.")
            }
        }
        Section("¿Qué tal ha ido la sesión?") {
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    ForEach(1...5, id: \.self) { ratingButton($0) }
                }
                Text(Self.ratings[feedback.comfort - 1].text)
                    .font(brand.font(.callout, weight: .semibold))
                    .accessibilityHidden(true)
            }
            .padding(.vertical, 6)
        }
        Section("¿Has notado algo en la piel?") {
            Toggle("Rojez", isOn: $feedback.redness)
            Toggle("Calor", isOn: $feedback.heat)
            Toggle("Picor", isOn: $feedback.itching)
            TextField("Nota (opcional)", text: $note)
        }
    }

    private func ratingButton(_ value: Int) -> some View {
        let selected = feedback.comfort == value
        return Button { feedback.comfort = value } label: {
            Text(Self.ratings[value - 1].face)
                .font(.title2)
                .opacity(selected ? 1 : 0.55)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(selected ? brand.coral.opacity(0.15) : .clear)
                .overlay(RoundedRectangle(cornerRadius: brand.radius)
                    .stroke(selected ? brand.coral : brand.inkSecondary.opacity(0.3), lineWidth: selected ? 2 : 1))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Self.ratings[value - 1].text)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("feedback.comfort.\(value)")
    }
}

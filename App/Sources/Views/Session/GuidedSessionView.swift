import SwiftUI
import SwiftData
import Brand
import DeviceKnowledge
import PlanEngine
import SessionPlayer

/// La pantalla estrella: checklist → reproductor sincronizado con el aparato → registro en 15 s.
struct GuidedSessionView: View {
    @Environment(\.brand) private var brand
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query private var devices: [DeviceRecord]
    @Query(sort: \StoredPlan.createdAt, order: .reverse) private var plans: [StoredPlan]

    let recipe: SessionRecipe
    /// Modo demo del tutorial: el tiempo va 20 veces más rápido y no se registra nada.
    var demo = false

    enum Stage { case checklist, playing, feedback }
    @State private var stage: Stage = .checklist
    @State private var checks: [Bool] = [false, false, false, false]
    @State private var player: SessionPlayer
    @State private var startedAt = Date.now
    @State private var lastEvent: PlayerEvent?
    @State private var hapticTick = 0
    @State private var feedback = SessionFeedback(level: 1, comfort: 4)
    @State private var note = ""
    @State private var showHelp: DeviceFunction?
    @State private var tutorial = ContentLoader.tutorial

    init(recipe: SessionRecipe, demo: Bool = false) {
        self.recipe = recipe
        self.demo = demo
        _player = State(initialValue: SessionPlayer(recipe: recipe))
    }

    private var speed: Double { demo ? 20 : 1 }
    private func now(_ date: Date) -> Double { date.timeIntervalSince(startedAt) * speed }

    var body: some View {
        NavigationStack {
            Group {
                switch stage {
                case .checklist: checklist
                case .playing: playing
                case .feedback: feedbackForm
                }
            }
            .padding(20)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cerrar") { UIApplication.shared.isIdleTimerDisabled = false; dismiss() }
                }
                if let f = player.currentBlock?.function {
                    ToolbarItem(placement: .primaryAction) {
                        Button { showHelp = f } label: { Image(systemName: "questionmark.circle") }
                            .accessibilityLabel("Ayuda sobre \(f.displayName)")
                    }
                }
            }
            .sheet(item: $showHelp) { f in NavigationStack { FunctionDetailView(function: f) } }
            .sensoryFeedback(.impact(weight: .medium), trigger: hapticTick)
        }
    }

    // MARK: Checklist

    private var checklist: some View {
        let first = recipe.blocks.first?.function
        let items = [
            "Aparato cargado (no se puede usar mientras carga)",
            "Cara limpia",
            "Producto para empezar: \(first.flatMap { f in f.recommendedProductID.map { _ in productName(f) } } ?? "opcional")",
            "Hoy no he usado productos muy irritantes",
        ]
        return VStack(alignment: .leading, spacing: 18) {
            SectionTitle(recipe.name)
            Text(recipe.functionsSummary).font(brand.font(.callout)).foregroundStyle(brand.inkSecondary)
            ForEach(items.indices, id: \.self) { i in
                Toggle(items[i], isOn: $checks[i]).font(brand.font(.body))
            }
            Spacer()
            Text("Pulsa «Empezar» a la vez que enciendes el aparato.")
                .font(brand.font(.footnote)).foregroundStyle(brand.inkSecondary)
            Button("Empezar") {
                startedAt = .now
                UIApplication.shared.isIdleTimerDisabled = true
                handle(player.start(at: 0))
                stage = .playing
            }
            .buttonStyle(.brandPrimary)
            .disabled(!checks.allSatisfy { $0 })
            .accessibilityIdentifier("session.start")
        }
    }

    // MARK: Reproductor

    private var playing: some View {
        TimelineView(.periodic(from: .now, by: demo ? 0.05 : 0.5)) { tl in
            let t = now(tl.date)
            VStack(spacing: 16) {
                if let block = player.currentBlock {
                    HStack {
                        Text("\(indexText)").font(brand.font(.footnote)).foregroundStyle(brand.inkSecondary)
                        Spacer()
                        if let level = block.level { BrandTag("Nivel \(level)") }
                    }
                    Text(block.function.displayName)
                        .font(.system(size: 44, weight: .light)).tracking(4)
                    ZStack {
                        CoralRing(progress: player.progress(now: t), glow: block.function != .cool)
                        VStack {
                            Text(timeString(player.remaining(now: t)))
                                .font(.system(size: 48, weight: .light, design: .default).monospacedDigit())
                            Text(phaseCaption).font(brand.font(.footnote)).foregroundStyle(brand.inkSecondary)
                        }
                    }
                    .frame(width: 230, height: 230)

                    FaceZoneView(function: block.function).frame(height: 110)

                    Text(productLine(block.function)).font(brand.font(.callout))
                    actionArea
                }
            }
            .onChange(of: Int(t)) { handle(player.update(now: now(.now))) }
        }
    }

    @ViewBuilder private var actionArea: some View {
        switch player.phase {
        case .awaitingButton(let i):
            VStack(spacing: 8) {
                Text(SessionPlayer.buttonInstruction(after: recipe.blocks[i - 1].function, next: recipe.blocks[i].function))
                    .font(brand.font(.callout, weight: .semibold)).multilineTextAlignment(.center)
                Button("Ya he pulsado") { handle(player.confirmNextFunction(at: now(.now))) }
                    .buttonStyle(.brandPrimary)
            }
        case .deviceOff:
            VStack(spacing: 8) {
                Text("El aparato se ha apagado solo. Enciéndelo y elige la función.")
                    .font(brand.font(.callout)).multilineTextAlignment(.center)
                Button("Continuar") { handle(player.confirmNextFunction(at: now(.now))) }
                    .buttonStyle(.brandPrimary)
            }
        default:
            if let f = player.currentBlock?.function {
                MovementGuideCard(function: f, steps: tutorial?.movementSteps(for: f) ?? [])
            }
        }
    }

    private var indexText: String {
        switch player.phase {
        case .running(let i), .awaitingButton(let i), .deviceOff(let i): "Función \(i + 1) de \(recipe.blocks.count)"
        default: ""
        }
    }

    private var phaseCaption: String {
        switch player.phase {
        case .awaitingButton: return "para el apagado automático"
        case .deviceOff: return "aparato apagado"
        default:
            if case .halfwayBeep = lastEvent { return "pasada la mitad" }
            return "restante"
        }
    }

    private func handle(_ events: [PlayerEvent]) {
        for e in events {
            lastEvent = e
            hapticTick += 1
            if e == .sessionFinished {
                UIApplication.shared.isIdleTimerDisabled = false
                feedback.level = recipe.blocks.compactMap(\.level).first ?? 1
                stage = demo ? .checklist : .feedback
                if demo { dismiss() }
            }
        }
    }

    // MARK: Registro postsesión (menos de 15 s)

    private var feedbackForm: some View {
        Form {
            Section("¿Cómo ha ido?") {
                Stepper("Nivel usado: \(feedback.level)", value: $feedback.level, in: DeviceSpec.levels)
                Picker("Sensación", selection: $feedback.comfort) {
                    ForEach(1...5, id: \.self) { Text("\($0)").tag($0) }
                }
                .pickerStyle(.segmented)
                Toggle("Rojez", isOn: $feedback.redness)
                Toggle("Calor", isOn: $feedback.heat)
                Toggle("Picor", isOn: $feedback.itching)
                TextField("Nota (opcional)", text: $note)
            }
            Section {
                Button("Guardar") { save() }.buttonStyle(.brandPrimary)
            } footer: {
                Text("Mañana, protección solar. Limpia el cabezal con un paño húmedo.")
            }
        }
    }

    private func save() {
        let log = SessionLog(recipe: recipe)
        log.runs = recipe.blocks.map { FunctionRun(function: $0.function, level: $0.function.hasLevels ? feedback.level : nil, seconds: $0.seconds) }
        log.comfort = feedback.comfort
        log.redness = feedback.redness
        log.heat = feedback.heat
        log.itching = feedback.itching
        log.note = note
        context.insert(log)

        if let device = devices.first {
            device.usedSecondsSinceCharge += recipe.totalSeconds
            for b in recipe.blocks where b.function.hasLevels { device.lastLevelByFunction[b.function.rawValue] = feedback.level }
        }
        if let stored = plans.first, var plan = stored.plan {
            let today = LocalDay(.now)
            if let i = plan.sessions.firstIndex(where: { $0.day == today }) { plan.sessions[i].status = .done }
            if feedback.hasIrritation {
                plan = PlanEngine.pauseForIrritation(from: today.adding(days: 1), in: plan)
            }
            stored.plan = plan
        }
        try? context.save()
        dismiss()
    }

    // MARK: Utilidades

    private func productName(_ f: DeviceFunction) -> String {
        ContentLoader.products.first { $0.id == f.recommendedProductID }?.name ?? "—"
    }

    private func productLine(_ f: DeviceFunction) -> String {
        f.recommendedProductID == nil ? "Producto opcional: RF Eyemas o Sérum Trifásico" : "Producto: \(productName(f))"
    }

    private func timeString(_ s: Double) -> String {
        let total = Int(s.rounded(.up))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

/// Guía de movimientos de la función en curso, a la vista mientras se hace.
struct MovementGuideCard: View {
    @Environment(\.brand) private var brand
    let function: DeviceFunction
    let steps: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Movimientos · \(function.displayName)")
                .font(brand.font(.footnote, weight: .semibold))
                .foregroundStyle(brand.coral)
            if steps.isEmpty {
                Text("Desliza despacio, hacia arriba y en círculos. Evita la nuez.")
                    .font(brand.font(.callout))
            } else {
                ForEach(Array(steps.enumerated()), id: \.offset) { i, step in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("\(i + 1)").font(brand.font(.footnote, weight: .semibold)).foregroundStyle(brand.inkSecondary)
                        Text(step).font(brand.font(.callout)).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(brand.surfaceMuted)
        .accessibilityElement(children: .combine)
    }
}

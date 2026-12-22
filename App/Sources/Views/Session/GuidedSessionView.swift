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
    @Query private var profiles: [UserProfile]
    @Query(sort: \StoredPlan.createdAt, order: .reverse) private var plans: [StoredPlan]

    let recipe: SessionRecipe
    /// Día del plan al que corresponde la sesión (puede ser anterior). nil si no es del plan.
    let planDay: LocalDay?
    /// Modo demo del tutorial: el tiempo va 20 veces más rápido y no se registra nada.
    var demo = false

    enum Stage { case checklist, playing, feedback }
    @State private var stage: Stage = .checklist
    @State private var player: SessionPlayer
    @State private var startedAt = Date.now
    @State private var lastEvent: PlayerEvent?
    @State private var hapticTick = 0
    @State private var feedback = SessionFeedback(level: 1, comfort: 4)
    @State private var note = ""
    @State private var showHelp: DeviceFunction?
    /// Live Activity y avisos con la app en segundo plano.
    @State private var companion: SessionCompanion
    @State private var tutorial = ContentLoader.tutorial

    init(recipe: SessionRecipe, planDay: LocalDay? = nil, demo: Bool = false) {
        self.recipe = recipe
        self.planDay = planDay
        self.demo = demo
        _player = State(initialValue: SessionPlayer(recipe: recipe))
        _companion = State(initialValue: SessionCompanion(enabled: !demo))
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
                    Button("Cerrar") { UIApplication.shared.isIdleTimerDisabled = false; companion.close(); dismiss() }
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
        .onDisappear { companion.close() }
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
            Text("Antes de empezar").font(brand.font(.headline, weight: .semibold))
            ForEach(items, id: \.self) { item in
                Label(item, systemImage: "checkmark.circle")
                    .font(brand.font(.body))
                    .foregroundStyle(brand.ink)
            }
            Spacer()
            Text("Pulsa «Todo listo» a la vez que enciendes el aparato.")
                .font(brand.font(.footnote)).foregroundStyle(brand.inkSecondary)
            Button("Todo listo, empezar") {
                startedAt = .now
                UIApplication.shared.isIdleTimerDisabled = true
                handle(player.start(at: 0))
                stage = .playing
            }
            .buttonStyle(.brandPrimary)
            .accessibilityIdentifier("session.start")
        }
    }

    // MARK: Reproductor

    private var playing: some View {
        TimelineView(.periodic(from: .now, by: demo ? 0.05 : 0.5)) { tl in
            let t = now(tl.date)
            ScrollView {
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
                    .frame(width: 200, height: 200)

                    // La foto de la guía de movimientos ya enseña la zona.
                    if tutorial?.movementGuide(for: block.function)?.image == nil {
                        FaceZoneView(function: block.function).frame(height: 110)
                    }

                    Text(productLine(block.function)).font(brand.font(.callout))
                    actionArea
                }
            }
            }
            .scrollIndicators(.hidden)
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
                pauseButton
            }
        case .deviceOff:
            VStack(spacing: 8) {
                Text("El aparato se ha apagado solo. Enciéndelo y elige la función.")
                    .font(brand.font(.callout)).multilineTextAlignment(.center)
                Button("Continuar") { handle(player.confirmNextFunction(at: now(.now))) }
                    .buttonStyle(.brandPrimary)
                pauseButton
            }
        case .paused(let i):
            let name = recipe.blocks[i].function.displayName
            VStack(spacing: 8) {
                Text("Sesión en pausa")
                    .font(brand.font(.headline, weight: .semibold))
                Text("Apaga el aparato manteniendo pulsado el botón (si no, se apaga solo en 1 minuto). Cuando puedas seguir, enciéndelo, elige \(name) y pulsa «Seguir».")
                    .font(brand.font(.callout)).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Seguir") { handle(player.resume(at: now(.now))) }
                    .buttonStyle(.brandPrimary)
                    .accessibilityIdentifier("session.resume")
            }
        default:
            if let f = player.currentBlock?.function {
                MovementGuideCard(function: f, guide: tutorial?.movementGuide(for: f), compact: true)
            }
        }
    }

    /// Pausa entre funciones: el aparato no tiene pausa, así que solo se ofrece cuando una
    /// función ha terminado y aún no ha empezado la siguiente.
    private var pauseButton: some View {
        Button {
            handle(player.pause(at: now(.now)))
        } label: {
            Label("Pausa", systemImage: "pause.fill")
        }
        .buttonStyle(.brandSecondary)
        .accessibilityIdentifier("session.pause")
    }

    private var indexText: String {
        switch player.phase {
        case .running(let i), .awaitingButton(let i), .deviceOff(let i), .paused(let i):
            "Función \(i + 1) de \(recipe.blocks.count)"
        default: ""
        }
    }

    private var phaseCaption: String {
        switch player.phase {
        case .awaitingButton: return "para el apagado automático"
        case .deviceOff: return "aparato apagado"
        case .paused: return "en pausa"
        default:
            if case .halfwayBeep = lastEvent { return "pasada la mitad" }
            return "restante"
        }
    }

    private func handle(_ events: [PlayerEvent]) {
        if !events.isEmpty {
            companion.playerChanged(player, origin: startedAt, now: now(.now), speed: speed)
        }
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
        let log = SessionLog(date: startedAt, recipe: recipe)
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
            // Cuenta la noche en que se empezó, aunque se guarde pasada la hora de corte.
            let night = LocalDay.night(of: startedAt)
            if let planDay {
                plan = PlanEngine.complete(planDay, on: night, in: plan, eligibility: profiles.first?.eligibility ?? .init())
            }
            if feedback.hasIrritation {
                plan = PlanEngine.pauseForIrritation(from: night.adding(days: 1), in: plan)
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

/// Sesión elegida para hacer ahora, con el día del plan al que corresponde.
struct PlayableSession: Identifiable {
    let recipe: SessionRecipe
    var planDay: LocalDay?
    var id: String { "\(planDay?.ordinal ?? 0)-\(recipe.id)" }

    init(recipe: SessionRecipe, planDay: LocalDay? = nil) {
        self.recipe = recipe
        self.planDay = planDay
    }

    init(_ session: ScheduledSession) { self.init(recipe: session.recipe, planDay: session.day) }
}

/// Guía de movimientos de una función: foto con las flechas, movimiento y zonas.
/// En la sesión (`compact`) la foto es más pequeña y se amplía al tocarla.
struct MovementGuideCard: View {
    @Environment(\.brand) private var brand
    let function: DeviceFunction
    let guide: TutorialContent.MovementGuide?
    var compact = false
    @State private var zoomed = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let name = guide?.image, UIImage(named: name) != nil {
                Button { zoomed = true } label: {
                    Image(name).resizable().scaledToFit()
                        .frame(maxWidth: .infinity, maxHeight: compact ? 190 : 420)
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Movimientos de \(function.displayName). Toca para ampliar.")
            }
            Text("Movimientos · \(function.displayName)")
                .font(brand.font(.footnote, weight: .semibold))
                .foregroundStyle(brand.coral)
            if let guide {
                Text(guide.movement).font(brand.font(.callout, weight: .semibold))
                ForEach(Array(guide.steps.enumerated()), id: \.offset) { _, step in
                    zoneLine(step)
                }
                if let note = guide.note {
                    Text(note).font(brand.font(.footnote)).foregroundStyle(brand.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                Text("Desliza despacio, hacia arriba y en círculos. Evita la nuez.")
                    .font(brand.font(.callout))
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(brand.surfaceMuted)
        .fullScreenCover(isPresented: $zoomed) {
            ZStack(alignment: .topTrailing) {
                Color.black.ignoresSafeArea()
                if let name = guide?.image {
                    Image(name).resizable().scaledToFit().frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                Button { zoomed = false } label: {
                    Image(systemName: "xmark.circle.fill").font(.system(size: 30)).foregroundStyle(.white)
                }
                .padding()
                .accessibilityLabel("Cerrar")
            }
        }
    }

    /// "Frente: círculos…" → zona en negrita y el resto normal.
    private func zoneLine(_ step: String) -> some View {
        let parts = step.split(separator: ":", maxSplits: 1).map(String.init)
        return HStack(alignment: .firstTextBaseline, spacing: 6) {
            Circle().fill(brand.coral).frame(width: 5, height: 5)
            if parts.count == 2 {
                (Text(parts[0] + ":").bold() + Text(parts[1]))
                    .font(brand.font(.callout)).fixedSize(horizontal: false, vertical: true)
            } else {
                Text(step).font(brand.font(.callout)).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

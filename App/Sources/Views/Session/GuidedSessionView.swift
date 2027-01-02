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

    let recipe: SessionRecipe
    /// Día del plan al que corresponde la sesión (puede ser anterior). nil si no es del plan.
    let planDay: LocalDay?
    /// Modo demo del tutorial: el tiempo va 20 veces más rápido y no se registra nada.
    var demo = false
    /// Se ha pedido terminar una sesión guardada sin seguirla.
    private var finishing = false

    enum Stage { case checklist, playing, feedback }
    @State private var stage: Stage = .checklist
    @State private var player: SessionPlayer
    @State private var startedAt = Date.now
    @State private var lastEvent: PlayerEvent?
    @State private var hapticTick = 0
    @State private var feedback = SessionFeedback(level: 1, comfort: 4)
    @State private var note = ""
    @State private var showHelp: DeviceFunction?
    @State private var askClose = false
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

    /// Retoma una sesión guardada o, con `finishing`, pasa directamente a registrarla.
    init(resuming snapshot: SessionSnapshot, finishing: Bool = false) {
        recipe = snapshot.player.recipe
        planDay = snapshot.planDay
        self.finishing = finishing
        _player = State(initialValue: snapshot.player)
        _startedAt = State(initialValue: snapshot.startedAt)
        _stage = State(initialValue: .playing)
        _companion = State(initialValue: SessionCompanion(enabled: true))
    }

    private var speed: Double {
        if demo { return 20 }
        #if DEBUG
        return UITestData.clockSpeed
        #else
        return 1
        #endif
    }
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
                    Button("Cerrar") { closeTapped() }
                        .accessibilityIdentifier("session.close")
                        .confirmationDialog("¿Qué hacemos con esta sesión?", isPresented: $askClose, titleVisibility: .visible) {
                            Button("Guardar y seguir más tarde") { keepForLater() }
                            Button("Terminar aquí y registrarla") { finishHere() }
                            Button("Borrarla, no he usado el aparato", role: .destructive) { discard() }
                            Button("Volver a la sesión", role: .cancel) {}
                        } message: {
                            Text("Puedes retomarla esta misma noche. Lo que ya has hecho cuenta para el descanso.")
                        }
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
        .onAppear {
            if !demo { SessionRecorder.isPlaying = true }
            resumeSnapshot()
        }
        .onDisappear {
            if !demo { SessionRecorder.isPlaying = false }
            companion.close()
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
                // Si quedaba una sesión de otra noche sin registrar, se registra antes de empezar esta.
                if !demo { SessionRecorder.closeExpired(in: context) }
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
                    .accessibilityIdentifier("session.continue")
                pauseButton
            }
        case .paused(let i):
            let name = recipe.blocks[i].function.displayName
            VStack(spacing: 8) {
                Text("Sesión en pausa")
                    .font(brand.font(.headline, weight: .semibold))
                Text(player.appliedSeconds(ofBlock: i, now: 0) > 0
                     ? "Progreso guardado: te quedan \(timeString(player.remaining(now: 0))) de \(name). Si es la batería, cárgalo; no se puede usar mientras carga. Para seguir, enciéndelo, elige \(name) y pulsa «Seguir». El aparato volverá a contar 4 minutos: apágalo cuando la app te avise."
                     : "Apaga el aparato manteniendo pulsado el botón. Cuando puedas seguir, enciéndelo, elige \(name) y pulsa «Seguir».")
                    .font(brand.font(.callout)).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Seguir") { handle(player.resume(at: now(.now))) }
                    .buttonStyle(.brandPrimary)
                    .disabled(!SessionSnapshot(startedAt: startedAt, planDay: planDay, player: player).canResume(at: .now))
                    .accessibilityIdentifier("session.resume")
                if !demo {
                    Button("Terminar aquí y registrarla") { finishHere() }
                        .buttonStyle(.brandSecondary)
                        .accessibilityIdentifier("session.finish")
                }
            }
        default:
            if case .running = player.phase {
                if player.mustTurnOffAfterCurrentBlock {
                    Text("Apaga el aparato cuando la cuenta llegue a cero.")
                        .font(brand.font(.callout, weight: .semibold)).multilineTextAlignment(.center)
                }
                Button {
                    handle(player.interrupt(at: now(.now)))
                } label: {
                    Label("El aparato se ha apagado", systemImage: "power")
                }
                .buttonStyle(.brandSecondary)
                .accessibilityIdentifier("session.deviceOff")
            }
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
            keepSnapshot()
        }
        for e in events {
            lastEvent = e
            hapticTick += 1
            if e == .sessionFinished {
                if demo { close() } else { showFeedback() }
            }
        }
    }

    // MARK: Registro postsesión (menos de 15 s)

    private var feedbackForm: some View {
        Form {
            if appliedSeconds < recipe.totalSeconds {
                Section("Sesión parcial") {
                    ForEach(Array(applied.enumerated()), id: \.offset) { _, block in
                        LabeledContent(block.function.displayName, value: timeString(Double(block.seconds)))
                    }
                }
            }
            FeedbackSection(feedback: $feedback, note: $note,
                            asksLevel: applied.contains { $0.function.hasLevels })
            Section {
                Button("Guardar") { save() }.buttonStyle(.brandPrimary)
            } footer: {
                Text("Mañana, protección solar. Limpia el cabezal con un paño húmedo.")
            }
        }
    }

    /// Lo que se ha aplicado hasta ahora.
    private var applied: [AppliedBlock] { player.appliedBlocks(now: now(.now)) }
    private var appliedSeconds: Int { applied.reduce(0) { $0 + $1.seconds } }

    private func save() {
        SessionRecorder.record(recipe, blocks: applied, date: startedAt, planDay: planDay,
                               feedback: feedback, note: note, in: context)
        SessionRecorder.discard(in: context)
        close()
    }

    // MARK: Cerrar sin perder el progreso

    private func closeTapped() {
        switch stage {
        case .checklist: close()
        case .playing: if demo { close() } else { askClose = true }
        case .feedback: save()
        }
    }

    /// Guarda la sesión tal y como está para retomarla después.
    private func keepForLater() {
        handle(player.interrupt(at: now(.now)))
        // Si justo ha acabado la última función, ya se está pidiendo el registro.
        if stage == .playing { close() }
    }

    private func finishHere() {
        player.finish(at: now(.now))
        keepSnapshot()
        companion.close()
        showFeedback()
    }

    private func discard() {
        SessionRecorder.discard(in: context)
        close()
    }

    private func close() {
        UIApplication.shared.isIdleTimerDisabled = false
        companion.close()
        dismiss()
    }

    private func showFeedback() {
        UIApplication.shared.isIdleTimerDisabled = false
        feedback.level = recipe.usualLevel
        stage = .feedback
    }

    private func keepSnapshot() {
        guard !demo else { return }
        SessionRecorder.keep(SessionSnapshot(startedAt: startedAt, planDay: planDay, player: player), in: context)
    }

    /// Vuelve a una sesión guardada: pone el reloj al día y sigue donde estaba.
    private func resumeSnapshot() {
        guard stage == .playing else { return }
        UIApplication.shared.isIdleTimerDisabled = true
        handle(player.update(now: now(.now)))
        guard stage == .playing else { return }
        if finishing {
            finishHere()
        } else if player.phase == .finished {
            showFeedback()
        } else {
            companion.playerChanged(player, origin: startedAt, now: now(.now), speed: speed)
        }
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
    /// Sesión guardada a medias que se retoma o, con `finishing`, se registra como está.
    var snapshot: SessionSnapshot?
    var finishing = false
    var id: String { "\(planDay?.ordinal ?? 0)-\(recipe.id)" }

    init(recipe: SessionRecipe, planDay: LocalDay? = nil) {
        self.recipe = recipe
        self.planDay = planDay
    }

    init(_ snapshot: SessionSnapshot, finishing: Bool = false) {
        self.init(recipe: snapshot.player.recipe, planDay: snapshot.planDay)
        self.snapshot = snapshot
        self.finishing = finishing
    }

    init(_ session: ScheduledSession) { self.init(recipe: session.recipe, planDay: session.day) }
}

extension GuidedSessionView {
    init(_ session: PlayableSession) {
        if let snapshot = session.snapshot {
            self.init(resuming: snapshot, finishing: session.finishing)
        } else {
            self.init(recipe: session.recipe, planDay: session.planDay)
        }
    }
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

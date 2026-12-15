import SwiftUI
import AVKit
import Brand
import DeviceKnowledge
import PlanEngine

/// Tutorial navegable basado en el manual. El contenido viene de tutorial.json y brand.json.
struct LearnView: View {
    @Environment(\.brand) private var brand
    @State private var query = ""
    private let content = ContentLoader.tutorial

    var body: some View {
        NavigationStack {
            List {
                if let content {
                    ForEach(filteredSections(content)) { section in
                        NavigationLink(value: section) {
                            Label(section.title, systemImage: section.icon)
                        }
                    }
                }
                Section { LegalNotice() }
            }
            .listStyle(.plain)
            .searchable(text: $query, prompt: "Buscar en el manual")
            .navigationTitle("Aprende")
            .navigationDestination(for: TutorialContent.Section.self) { TutorialSectionView(section: $0) }
            .navigationDestination(for: DeviceFunction.self) { FunctionDetailView(function: $0) }
        }
    }

    private func filteredSections(_ c: TutorialContent) -> [TutorialContent.Section] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return c.sections }
        return c.sections.filter { s in
            ([s.title, s.body ?? ""] + (s.steps ?? []) + (s.parts?.flatMap { [$0.name, $0.text] } ?? []))
                .contains { $0.lowercased().contains(q) }
        }
    }
}

struct TutorialSectionView: View {
    @Environment(\.brand) private var brand
    let section: TutorialContent.Section
    @State private var selectedPart: TutorialContent.Part?
    @State private var demoRecipe: SessionRecipe?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if let id = section.videoID, let video = brand.config.videos.first(where: { $0.id == id }) {
                    BrandVideoPlayer(video: video)
                }
                if let body = section.body { Text(body).font(brand.font(.body)) }
                if let parts = section.parts {
                    ForEach(parts) { part in
                        Button { selectedPart = part } label: {
                            HStack { Text(part.name).font(brand.font(.body)); Spacer(); Image(systemName: "chevron.right") }
                                .padding(.vertical, 8)
                        }
                        .foregroundStyle(brand.ink)
                        Divider()
                    }
                }
                if let steps = section.steps {
                    ForEach(Array(steps.enumerated()), id: \.offset) { i, step in
                        HStack(alignment: .top, spacing: 12) {
                            Text("\(i + 1)").font(brand.font(.headline, weight: .semibold)).foregroundStyle(brand.coral)
                            Text(step).font(brand.font(.body))
                        }
                    }
                }
                switch section.id {
                case "functions":
                    ForEach(DeviceFunction.allCases) { f in
                        NavigationLink(value: f) {
                            HStack {
                                Text(f.displayName).font(brand.font(.headline, weight: .semibold))
                                Text(f.zone.displayName).font(brand.font(.footnote)).foregroundStyle(brand.inkSecondary)
                                Spacer()
                                if f.usesRadiofrequency { BrandTag("RF") }
                            }
                            .padding(.vertical, 6)
                        }
                        .foregroundStyle(brand.ink)
                        Divider()
                    }
                case "products":
                    ForEach(ContentLoader.products) { p in
                        VStack(alignment: .leading) {
                            Rectangle().fill(brand.surfaceMuted).frame(height: 120)
                                .overlay(Image(systemName: "drop").font(.largeTitle).foregroundStyle(brand.coral))
                            Text(p.name).font(brand.font(.headline, weight: .semibold))
                            Text(p.subtitle).font(brand.font(.footnote)).foregroundStyle(brand.inkSecondary)
                        }
                    }
                case "faq":
                    ForEach(ContentLoader.tutorial?.faq ?? []) { f in
                        DisclosureGroup(f.q) { Text(f.a).font(brand.font(.callout)).padding(.top, 4) }
                            .font(brand.font(.body, weight: .semibold))
                    }
                case "real-experiences":
                    ForEach(brand.config.videos.filter { $0.placement.contains("real-experiences") }) {
                        BrandVideoPlayer(video: $0)
                    }
                case "how-to-session":
                    Button("Practicar ahora") { demoRecipe = .officialA }.buttonStyle(.brandPrimary)
                default:
                    EmptyView()
                }
            }
            .padding(20)
        }
        .navigationTitle(section.title)
        .sheet(item: $selectedPart) { part in
            VStack(alignment: .leading, spacing: 12) {
                SectionTitle(part.name)
                Text(part.text).font(brand.font(.body))
            }
            .padding(24)
            .presentationDetents([.fraction(0.3)])
        }
        .fullScreenCover(item: $demoRecipe) { GuidedSessionView(recipe: $0, demo: true) }
    }
}

struct FunctionDetailView: View {
    @Environment(\.brand) private var brand
    let function: DeviceFunction

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                FaceZoneView(function: function).frame(height: 220).frame(maxWidth: .infinity)
                SectionTitle("Tecnologías")
                Text(function.technologies.joined(separator: " · ")).font(brand.font(.body))
                SectionTitle("Zona")
                Text(function.zone.displayName).font(brand.font(.body))
                SectionTitle("Producto")
                Text(ContentLoader.products.first { $0.id == function.recommendedProductID }?.name
                     ?? "Opcional: RF Eyemas o Sérum Trifásico").font(brand.font(.body))
                if let note = function.usageNote { Text(note).font(brand.font(.callout)).foregroundStyle(brand.inkSecondary) }
                SectionTitle("Límite")
                Text(limitText).font(brand.font(.body))
            }
            .padding(20)
        }
        .navigationTitle(function.displayName)
    }

    private var limitText: String {
        switch function.limitGroup {
        case .radiofrequency: "Con RF: máximo 8 minutos por sesión sumando CLEAN, IMPORT, RF y EYE. Noches alternas."
        case .nonRadiofrequency: "Sin RF: máximo 8 minutos por sesión sumando EMS y JAW. Noches alternas."
        case .cool: "Puede ser diario, máximo 4 minutos."
        }
    }
}

/// Vídeo oficial en streaming desde masderm.com, con póster mientras carga.
/// Usa el reproductor nativo de iOS: al darle a reproducir se abre a pantalla completa
/// (con su botón para ampliar o reducir y giro a horizontal) y suena aunque el iPhone
/// esté en silencio, como en cualquier app de vídeo.
struct BrandVideoPlayer: View {
    @Environment(\.brand) private var brand
    let video: BrandConfig.Video
    @State private var player: AVPlayer?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack {
                if let player {
                    NativeVideoPlayer(player: player)
                        .task {
                            // Esperar a que el reproductor esté en pantalla para que
                            // pueda pasar a pantalla completa al empezar.
                            try? await Task.sleep(for: .milliseconds(250))
                            player.play()
                        }
                        .onDisappear { player.pause() }
                } else {
                    Button(action: start) {
                        ZStack {
                            AsyncImage(url: video.poster) { img in img.resizable().scaledToFill() } placeholder: { brand.surfaceMuted }
                            Image(systemName: "play.circle.fill")
                                .font(.system(size: 56))
                                .foregroundStyle(.white)
                                .shadow(radius: 6)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Reproducir \(video.title)")
                }
            }
            .aspectRatio(16 / 9, contentMode: .fit)
            .background(Color.black)
            .clipped()
            Text(video.title).font(brand.font(.footnote)).foregroundStyle(brand.inkSecondary)
        }
    }

    private func start() {
        VideoAudio.activate()
        player = AVPlayer(url: video.url)
    }
}

/// Sesión de audio para vídeo: con la categoría por defecto, iOS silencia el sonido
/// si el interruptor de silencio del iPhone está activado.
enum VideoAudio {
    @MainActor static func activate() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .moviePlayback)
        try? session.setActive(true)
    }
}

/// AVPlayerViewController de AVKit: trae el botón de pantalla completa, AirPlay y
/// Picture in Picture, que el VideoPlayer de SwiftUI no tiene.
struct NativeVideoPlayer: UIViewControllerRepresentable {
    let player: AVPlayer

    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let controller = AVPlayerViewController()
        controller.player = player
        controller.showsPlaybackControls = true
        controller.videoGravity = .resizeAspect
        controller.entersFullScreenWhenPlaybackBegins = true
        controller.exitsFullScreenWhenPlaybackEnds = true
        controller.allowsPictureInPicturePlayback = true
        return controller
    }

    func updateUIViewController(_ controller: AVPlayerViewController, context: Context) {
        if controller.player !== player { controller.player = player }
    }
}

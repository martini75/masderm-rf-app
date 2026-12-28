import SwiftUI
import AVKit
import Brand
import DeviceKnowledge
import PlanEngine

/// Tutorial navegable basado en el manual. El contenido viene de tutorial.json y brand.json.
struct LearnView: View {
    @Environment(\.brand) private var brand
    @State private var query = ""
    private var content: TutorialContent? { ContentLoader.tutorial }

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
            // Siempre a la vista: con el SDK de iOS 27 el buscador empieza escondido.
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Buscar en el manual")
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
                            ProductImage(product: p).frame(height: 160)
                            Text(p.name).font(brand.font(.headline, weight: .semibold))
                            Text(p.subtitle).font(brand.font(.footnote)).foregroundStyle(brand.inkSecondary)
                            BuyLink(product: p)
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
                if let p = ContentLoader.products.first(where: { $0.id == function.recommendedProductID }) {
                    BuyLink(product: p)
                }
                if let note = function.usageNote { Text(note).font(brand.font(.callout)).foregroundStyle(brand.inkSecondary) }
                SectionTitle("Movimientos")
                MovementGuideCard(function: function, guide: ContentLoader.tutorial?.movementGuide(for: function))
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

/// Vídeo oficial en streaming desde masderm.com. En la lista se ve el póster; al tocarlo
/// el vídeo se abre siempre a pantalla completa (fondo negro, vertical u horizontal según
/// el vídeo, con giro a horizontal) y suena aunque el iPhone esté en silencio.
struct BrandVideoPlayer: View {
    @Environment(\.brand) private var brand
    let video: BrandConfig.Video
    @State private var isPlaying = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button { isPlaying = true } label: {
                ZStack {
                    Color.black
                    AsyncImage(url: video.poster) { img in img.resizable().scaledToFill() } placeholder: { brand.surfaceMuted }
                    Image(systemName: "play.circle.fill")
                        .font(.system(size: 56))
                        .foregroundStyle(.white)
                        .shadow(radius: 6)
                }
                .aspectRatio(16 / 9, contentMode: .fit)
                .clipped()
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Reproducir \(video.title)")
            Text(video.title).font(brand.font(.footnote)).foregroundStyle(brand.inkSecondary)
        }
        .fullScreenCover(isPresented: $isPlaying) {
            FullScreenVideo(url: video.url)
        }
    }
}

/// Reproductor a pantalla completa con botón de cerrar.
struct FullScreenVideo: View {
    @Environment(\.dismiss) private var dismiss
    let url: URL
    @State private var player: AVPlayer?

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.black.ignoresSafeArea()
            if let player {
                NativeVideoPlayer(player: player).ignoresSafeArea()
            }
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(.black.opacity(0.45), in: Circle())
            }
            .padding(.leading, 16)
            .padding(.top, 8)
            .accessibilityLabel("Cerrar vídeo")
        }
        .statusBarHidden()
        .onAppear {
            VideoAudio.activate()
            OrientationLock.allowRotation()
            let p = AVPlayer(url: url)
            player = p
            p.play()
        }
        .onDisappear {
            player?.pause()
            player = nil
            OrientationLock.backToPortrait()
        }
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

/// AVPlayerViewController de AVKit, con sus controles nativos (pausa, barra de tiempo,
/// AirPlay, Picture in Picture). El vídeo se ajusta a la pantalla sin recortarse.
struct NativeVideoPlayer: UIViewControllerRepresentable {
    let player: AVPlayer

    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let controller = AVPlayerViewController()
        controller.player = player
        controller.showsPlaybackControls = true
        controller.videoGravity = .resizeAspect
        controller.allowsPictureInPicturePlayback = true
        controller.view.backgroundColor = .black
        return controller
    }

    func updateUIViewController(_ controller: AVPlayerViewController, context: Context) {
        if controller.player !== player { controller.player = player }
    }
}

/// «Comprar» que lleva a la ficha del producto en la tienda. No aparece si el producto no tiene enlace.
struct BuyLink: View {
    @Environment(\.brand) private var brand
    let product: Product

    var body: some View {
        if let url = product.url {
            Link(destination: url) {
                Label("Comprar \(product.name)", systemImage: "bag")
                    .font(brand.font(.footnote, weight: .semibold))
                    .foregroundStyle(brand.coral)
            }
            .padding(.top, 2)
        }
    }
}

/// Foto del producto descargada de la tienda; mientras carga o si no hay red, el icono de siempre.
struct ProductImage: View {
    @Environment(\.brand) private var brand
    let product: Product

    var body: some View {
        Rectangle().fill(.white)
            .overlay {
                AsyncImage(url: product.imageURL) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFit().padding(8)
                    } else {
                        Image(systemName: "drop").font(.largeTitle).foregroundStyle(brand.coral)
                    }
                }
            }
            .background(brand.surfaceMuted)
            .clipped()
            .accessibilityLabel(product.name)
    }
}

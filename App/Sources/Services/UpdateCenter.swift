import Foundation
import CryptoKit
import Observation
import Brand
import Updates

/// Actualizaciones automáticas, como en Ferdinands, adaptadas a una app nativa:
///
/// - **Contenido por aire.** El manual (tutorial.json), los productos y la marca se descargan
///   solos al abrir la app y al volver a ella (como mucho cada 5 minutos) y se aplican en el
///   momento, sin reiniciar. Es lo que en Ferdinands hace expo-updates con el JavaScript.
/// - **Aviso de compilación nueva.** Si hay en TestFlight una compilación más nueva que la
///   instalada, sale una banda que lleva a TestFlight con un toque. Lo nativo (pantallas,
///   permisos, icono) solo cambia instalando, igual que en Ferdinands.
///
/// Todo sale de una única dirección (`MasdermUpdatesFeedURL` en Info.plist), que hoy es la
/// rama `actualizaciones` del repositorio. Los fallos de red se callan: la siguiente vuelta a
/// primer plano reintenta sola.
@Observable @MainActor
final class UpdateCenter {
    static let shared = UpdateCenter()

    /// Nombres de contenido que esta app sabe leer, con su validador.
    private static let validators: [String: (Data) -> Bool] = [
        "tutorial": { (try? JSONDecoder().decode(TutorialContent.self, from: $0)) != nil },
        "products": { (try? JSONDecoder().decode([Product].self, from: $0)) != nil },
        "brand": { (try? JSONDecoder().decode(BrandConfig.self, from: $0)) != nil },
    ]

    let installedVersion: String
    let installedBuild: String

    private(set) var tutorial: TutorialContent?
    private(set) var products: [Product] = []
    private(set) var brand: BrandConfig = .fallback
    /// Compilación más nueva publicada en TestFlight, si la hay.
    private(set) var newRelease: ReleaseManifest?
    /// Cuándo llegó el último contenido por aire. nil = el que trae la compilación.
    private(set) var contentUpdatedAt: Date?
    private(set) var lastCheck: Date?
    private(set) var isChecking = false
    /// Para no volver a enseñar la banda de una compilación que ya se cerró.
    var dismissedBuild: Int? = UserDefaults.standard.object(forKey: "updates.dismissedBuild") as? Int {
        didSet { UserDefaults.standard.set(dismissedBuild, forKey: "updates.dismissedBuild") }
    }

    private let store: ContentStore
    private let feedURL: URL?
    private let session: URLSession

    private init() {
        let info = Bundle.main.infoDictionary ?? [:]
        installedVersion = info["CFBundleShortVersionString"] as? String ?? "—"
        installedBuild = info["CFBundleVersion"] as? String ?? "—"
        feedURL = (info["MasdermUpdatesFeedURL"] as? String).flatMap { $0.isEmpty ? nil : URL(string: $0) }

        let caches = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        store = ContentStore(directory: caches.appendingPathComponent("ContenidoPorAire", isDirectory: true),
                             build: installedBuild,
                             hash: { SHA256.hash(data: $0).map { String(format: "%02x", $0) }.joined() })

        let config = URLSessionConfiguration.ephemeral
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.timeoutIntervalForRequest = 15
        session = URLSession(configuration: config)

        reloadContent()
    }

    var showsReleaseBanner: Bool {
        guard let newRelease else { return false }
        return newRelease.build != dismissedBuild
    }

    // MARK: Contenido

    /// El JSON que hay que usar: el descargado si lo hay, si no el de la compilación.
    func data(named name: String) -> Data? {
        store.data(named: name) ?? Self.bundledData(name)
    }

    private static func bundledData(_ name: String) -> Data? {
        Bundle.main.url(forResource: name, withExtension: "json").flatMap { try? Data(contentsOf: $0) }
    }

    private func decode<T: Decodable>(_ name: String, as type: T.Type) -> T? {
        // Si el descargado no se pudiera leer (no debería: se valida al guardarlo), se usa el
        // de la compilación.
        if let d = store.data(named: name), let v = try? JSONDecoder().decode(T.self, from: d) { return v }
        return Self.bundledData(name).flatMap { try? JSONDecoder().decode(T.self, from: $0) }
    }

    private func reloadContent() {
        tutorial = decode("tutorial", as: TutorialContent.self)
        products = decode("products", as: [Product].self) ?? []
        brand = decode("brand", as: BrandConfig.self) ?? .fallback
        contentUpdatedAt = store.lastUpdate
    }

    /// Vuelve al contenido de la compilación (para Perfil › Versión).
    func resetContent() {
        store.reset()
        reloadContent()
    }

    // MARK: Comprobar

    /// Al abrir y al volver a primer plano: con freno de 5 minutos.
    func checkIfDue() async {
        guard UpdateSchedule.isDue(lastCheck: lastCheck, now: .now) else { return }
        await checkNow()
    }

    func checkNow() async {
        guard let feedURL, !isChecking else { return }
        isChecking = true
        defer { isChecking = false }
        lastCheck = .now

        if let data = await fetch(feedURL.appendingPathComponent("release.json")),
           let release = try? ReleaseManifest.decode(data) {
            newRelease = release.isNewer(thanInstalledBuild: installedBuild) ? release : nil
        }

        guard let data = await fetch(feedURL.appendingPathComponent("contenido/manifest.json")),
              let manifest = try? ContentManifest.decode(data) else { return }
        let bundledHashes = Dictionary(uniqueKeysWithValues: Self.validators.keys.compactMap { name in
            Self.bundledData(name).map { (name, SHA256.hash(data: $0).map { String(format: "%02x", $0) }.joined()) }
        })
        let pending = store.pending(in: manifest, known: Set(Self.validators.keys)) { bundledHashes[$0] }
        var changed = false
        for name in pending {
            guard let expected = manifest.files[name], let validate = Self.validators[name],
                  let file = await fetch(feedURL.appendingPathComponent("contenido/\(name).json")) else { continue }
            if store.accept(name: name, data: file, expectedHash: expected, validate: validate) { changed = true }
        }
        if changed { reloadContent() }
    }

    private func fetch(_ url: URL) async -> Data? {
        guard let result = try? await session.data(from: url),
              (result.1 as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return result.0
    }
}

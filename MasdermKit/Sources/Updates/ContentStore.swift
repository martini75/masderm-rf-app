import Foundation

/// Lista de archivos de contenido publicados: nombre → huella SHA-256 (hex en minúsculas).
/// La escribe el workflow «Publicar contenido» en `contenido/manifest.json`.
public struct ContentManifest: Codable, Sendable, Hashable {
    public var publishedAt: Date?
    public var commit: String?
    public var files: [String: String]

    public init(publishedAt: Date? = nil, commit: String? = nil, files: [String: String]) {
        self.publishedAt = publishedAt
        self.commit = commit
        self.files = files
    }

    public static func decode(_ data: Data) throws -> ContentManifest {
        try FeedCoding.decoder.decode(ContentManifest.self, from: data)
    }
}

/// Contenido actualizado por aire: guarda en disco los JSON descargados (tutorial, productos,
/// marca) y decide cuáles hay que bajar.
///
/// Es el equivalente, en una app nativa, de las actualizaciones por aire de Ferdinands.
/// Apple no deja descargar código, pero sí datos: el manual, el catálogo y la marca viven en
/// JSON, así que se pueden cambiar sin pasar por TestFlight.
///
/// Tres reglas, cada una con su fallo detrás:
///
/// 1. **Nada que no se pueda leer entra.** Antes de guardar un archivo se comprueba su huella
///    (que llegó entero) y que la app sabe leerlo (`validate`). Si un día se publica un JSON
///    con un formato que esta versión no entiende, se queda con el que tenía.
/// 2. **La caché es de una compilación.** Al instalar una compilación nueva se tira la caché:
///    la compilación trae dentro el contenido de su momento, que puede ser más nuevo que lo
///    descargado. Sin esto, un iPhone recién actualizado enseñaría un manual más viejo que el
///    que trae (el falso positivo que tuvo Ferdinands el 23 de agosto de 2026).
/// 3. **Solo se bajan los nombres que la app conoce.** Lo que publique el servidor de más se
///    ignora.
public final class ContentStore: Sendable {
    public typealias Hasher = @Sendable (Data) -> String

    struct Info: Codable {
        var build: String
        var hashes: [String: String]
        var updatedAt: Date?
    }

    public let directory: URL
    public let build: String
    private let hash: Hasher

    public init(directory: URL, build: String, hash: @escaping Hasher) {
        self.directory = directory
        self.build = build
        self.hash = hash
        prepare()
    }

    private var infoURL: URL { directory.appendingPathComponent("info.json") }
    private func fileURL(_ name: String) -> URL { directory.appendingPathComponent("\(name).json") }

    private func readInfo() -> Info? {
        guard let data = try? Data(contentsOf: infoURL) else { return nil }
        return try? FeedCoding.decoder.decode(Info.self, from: data)
    }

    private func writeInfo(_ info: Info) throws {
        try FeedCoding.encoder.encode(info).write(to: infoURL, options: .atomic)
    }

    /// Regla 2: si la caché es de otra compilación, se tira.
    private func prepare() {
        let fm = FileManager.default
        if let info = readInfo(), info.build != build {
            try? fm.removeItem(at: directory)
        }
        try? fm.createDirectory(at: directory, withIntermediateDirectories: true)
        if readInfo() == nil {
            try? writeInfo(Info(build: build, hashes: [:], updatedAt: nil))
        }
    }

    /// El archivo descargado, si lo hay.
    public func data(named name: String) -> Data? {
        guard readInfo()?.hashes[name] != nil else { return nil }
        return try? Data(contentsOf: fileURL(name))
    }

    /// Cuándo se guardó el último archivo descargado. nil = se usa el contenido de la compilación.
    public var lastUpdate: Date? { readInfo()?.updatedAt }

    /// Qué archivos hay que bajar: los conocidos cuya huella publicada no coincide con la del
    /// que se usa ahora (el descargado o, si no hay, el que trae la compilación).
    public func pending(in manifest: ContentManifest,
                        known: Set<String>,
                        bundledHash: (String) -> String?) -> [String] {
        let cached = readInfo()?.hashes ?? [:]
        return manifest.files.keys.sorted().filter { name in
            guard known.contains(name), let remote = manifest.files[name] else { return false }
            let current = cached[name] ?? bundledHash(name)
            return current?.lowercased() != remote.lowercased()
        }
    }

    /// Regla 1: guarda un archivo solo si llegó entero y la app sabe leerlo.
    @discardableResult
    public func accept(name: String, data: Data, expectedHash: String,
                       now: Date = Date(), validate: (Data) -> Bool) -> Bool {
        guard hash(data).lowercased() == expectedHash.lowercased(), validate(data) else { return false }
        do {
            try data.write(to: fileURL(name), options: .atomic)
            var info = readInfo() ?? Info(build: build, hashes: [:], updatedAt: nil)
            info.hashes[name] = expectedHash.lowercased()
            info.updatedAt = now
            try writeInfo(info)
            return true
        } catch {
            return false
        }
    }

    /// Vuelve al contenido que trae la compilación.
    public func reset() {
        try? FileManager.default.removeItem(at: directory)
        prepare()
    }
}

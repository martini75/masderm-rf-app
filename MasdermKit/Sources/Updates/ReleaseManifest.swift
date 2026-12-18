import Foundation

/// La última compilación publicada en TestFlight, tal y como la escribe el workflow
/// «Subir a TestFlight» en `release.json` cuando Apple ha terminado de procesarla.
public struct ReleaseManifest: Codable, Sendable, Hashable {
    /// Versión visible: «1.0.2».
    public var version: String
    /// Número de compilación (CFBundleVersion). Crece en cada subida.
    public var build: Int
    /// A dónde lleva el toque: la app en TestFlight.
    public var url: URL
    public var publishedAt: Date?
    /// Una línea opcional sobre qué trae.
    public var notes: String?

    public init(version: String, build: Int, url: URL, publishedAt: Date? = nil, notes: String? = nil) {
        self.version = version
        self.build = build
        self.url = url
        self.publishedAt = publishedAt
        self.notes = notes
    }

    public static func decode(_ data: Data) throws -> ReleaseManifest {
        try FeedCoding.decoder.decode(ReleaseManifest.self, from: data)
    }

    /// Si esta compilación es más nueva que la instalada.
    ///
    /// Se compara el número de compilación y no la versión visible: la versión se puede
    /// repetir entre subidas (1.0.1 (9), 1.0.1 (10)…) y el número no. Si no se sabe qué
    /// número tiene la instalada (una compilación hecha a mano), no se avisa: un aviso
    /// que no se puede justificar es ruido.
    public func isNewer(thanInstalledBuild installed: String?) -> Bool {
        guard let installed, let number = Int(installed.trimmingCharacters(in: .whitespaces)) else { return false }
        return build > number
    }
}

enum FeedCoding {
    static var decoder: JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }
    static var encoder: JSONEncoder {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.sortedKeys, .prettyPrinted]
        return e
    }
}

import Foundation
import Testing
@testable import Updates

/// Huella de prueba: en la app es SHA-256 (CryptoKit); aquí basta con algo determinista.
private let fakeHash: ContentStore.Hasher = { data in data.base64EncodedString() }

private func tempDir() -> URL {
    FileManager.default.temporaryDirectory.appendingPathComponent("masderm-updates-\(UUID().uuidString)")
}

@Suite struct UpdateScheduleTests {
    @Test func firstCheckIsAlwaysDue() {
        #expect(UpdateSchedule.isDue(lastCheck: nil, now: .now))
    }

    @Test func throttlesToFiveMinutes() {
        let t0 = Date(timeIntervalSince1970: 1_000_000)
        #expect(!UpdateSchedule.isDue(lastCheck: t0, now: t0.addingTimeInterval(60)))
        #expect(!UpdateSchedule.isDue(lastCheck: t0, now: t0.addingTimeInterval(299)))
        #expect(UpdateSchedule.isDue(lastCheck: t0, now: t0.addingTimeInterval(300)))
    }
}

@Suite struct ReleaseManifestTests {
    let json = """
    {"version":"1.0.2","build":14,"url":"https://beta.itunes.apple.com/v1/app/123","publishedAt":"2026-12-17T10:00:00Z"}
    """

    @Test func decodesWhatTheWorkflowWrites() throws {
        let m = try ReleaseManifest.decode(Data(json.utf8))
        #expect(m.version == "1.0.2")
        #expect(m.build == 14)
        #expect(m.publishedAt != nil)
        #expect(m.notes == nil)
    }

    @Test func comparesBuildNumbers() throws {
        let m = try ReleaseManifest.decode(Data(json.utf8))
        #expect(m.isNewer(thanInstalledBuild: "10"))
        #expect(!m.isNewer(thanInstalledBuild: "14"))
        #expect(!m.isNewer(thanInstalledBuild: "15"))
    }

    @Test func unknownInstalledBuildNeverWarns() throws {
        let m = try ReleaseManifest.decode(Data(json.utf8))
        #expect(!m.isNewer(thanInstalledBuild: nil))
        #expect(!m.isNewer(thanInstalledBuild: "1.0.1"))
    }
}

@Suite struct ContentStoreTests {
    let tutorialV2 = Data(#"{"version":2}"#.utf8)

    @Test func nothingCachedAtStart() {
        let store = ContentStore(directory: tempDir(), build: "10", hash: fakeHash)
        #expect(store.data(named: "tutorial") == nil)
        #expect(store.lastUpdate == nil)
    }

    @Test func pendingSkipsFilesEqualToTheBundledOnes() {
        let store = ContentStore(directory: tempDir(), build: "10", hash: fakeHash)
        let bundled = ["tutorial": "AAA", "products": "BBB"]
        let manifest = ContentManifest(files: ["tutorial": "AAA", "products": "CCC", "intruso": "ZZZ"])
        let pending = store.pending(in: manifest, known: ["tutorial", "products", "brand"]) { bundled[$0] }
        #expect(pending == ["products"])
    }

    @Test func acceptsOnlyIntactReadableFiles() {
        let store = ContentStore(directory: tempDir(), build: "10", hash: fakeHash)
        let good = fakeHash(tutorialV2)
        // Huella que no cuadra: llegó cortado o es otro archivo.
        #expect(!store.accept(name: "tutorial", data: tutorialV2, expectedHash: "otra", validate: { _ in true }))
        // Cuadra, pero esta versión de la app no lo sabe leer.
        #expect(!store.accept(name: "tutorial", data: tutorialV2, expectedHash: good, validate: { _ in false }))
        #expect(store.data(named: "tutorial") == nil)

        let now = Date(timeIntervalSince1970: 2_000_000)
        #expect(store.accept(name: "tutorial", data: tutorialV2, expectedHash: good, now: now, validate: { _ in true }))
        #expect(store.data(named: "tutorial") == tutorialV2)
        #expect(store.lastUpdate == now)
    }

    @Test func downloadedFileStopsBeingPending() {
        let store = ContentStore(directory: tempDir(), build: "10", hash: fakeHash)
        let h = fakeHash(tutorialV2)
        store.accept(name: "tutorial", data: tutorialV2, expectedHash: h, validate: { _ in true })
        let manifest = ContentManifest(files: ["tutorial": h])
        #expect(store.pending(in: manifest, known: ["tutorial"]) { _ in "viejo" }.isEmpty)
    }

    @Test func newBuildDiscardsTheCache() {
        let dir = tempDir()
        let old = ContentStore(directory: dir, build: "10", hash: fakeHash)
        old.accept(name: "tutorial", data: tutorialV2, expectedHash: fakeHash(tutorialV2), validate: { _ in true })

        let sameBuild = ContentStore(directory: dir, build: "10", hash: fakeHash)
        #expect(sameBuild.data(named: "tutorial") == tutorialV2)

        let newBuild = ContentStore(directory: dir, build: "11", hash: fakeHash)
        #expect(newBuild.data(named: "tutorial") == nil)
        #expect(newBuild.lastUpdate == nil)
    }

    @Test func resetGoesBackToTheBundledContent() {
        let store = ContentStore(directory: tempDir(), build: "10", hash: fakeHash)
        store.accept(name: "tutorial", data: tutorialV2, expectedHash: fakeHash(tutorialV2), validate: { _ in true })
        store.reset()
        #expect(store.data(named: "tutorial") == nil)
    }
}

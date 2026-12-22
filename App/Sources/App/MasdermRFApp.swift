import SwiftUI
import SwiftData
import Brand
import UIKit

@main
struct MasdermRFApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @Environment(\.scenePhase) private var scenePhase
    private let updates = UpdateCenter.shared

    init() {
        NotificationService.shared.activate()
        // Si la app se cerró a la fuerza en mitad de una sesión, no dejar la Live Activity colgada.
        Task { await SessionLiveActivity.endOrphans() }
    }

    var body: some Scene {
        let brand = BrandTheme(config: updates.brand)
        WindowGroup {
            RootView()
                .environment(\.brand, brand)
                .tint(brand.coral)
                // La paleta de Masderm es clara (fondo blanco, texto negro). Sin esto, con el
                // iPhone en modo oscuro los textos del sistema salen en blanco sobre blanco.
                .preferredColorScheme(.light)
                // Actualizaciones automáticas: al abrir y cada vez que se vuelve a la app
                // (con freno de 5 minutos dentro de UpdateCenter).
                .task { await updates.checkIfDue() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await updates.checkIfDue() } }
        }
        .modelContainer(for: AppSchema.models,
                        inMemory: ProcessInfo.processInfo.arguments.contains("-uitest-reset"))
    }
}

/// Muestra el onboarding hasta que se completa; después, las pestañas.
struct RootView: View {
    @Query private var profiles: [UserProfile]

    var body: some View {
        if let profile = profiles.first, profile.onboardingCompleted {
            MainTabView()
        } else {
            OnboardingFlow()
        }
    }
}

struct MainTabView: View {
    private let updates = UpdateCenter.shared

    var body: some View {
        TabView {
            Tab("Hoy", systemImage: "sun.max") { TodayView() }
            Tab("Calendario", systemImage: "calendar") { PlanCalendarView() }
            Tab("Progreso", systemImage: "chart.line.uptrend.xyaxis") { ProgressScreen() }
            Tab("Aprende", systemImage: "book") { LearnView() }
            Tab("Perfil", systemImage: "person") { ProfileView() }
        }
        .background { ReminderSync() }
        .background { OpenSessionSync() }
        .safeAreaInset(edge: .top, spacing: 0) {
            UpdateBanner(updates: updates)
                .animation(.easeInOut, value: updates.showsReleaseBanner)
        }
    }
}

/// La app va en vertical, salvo cuando un vídeo está a pantalla completa: entonces se
/// puede girar el iPhone para verlo en horizontal.
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        OrientationLock.allowLandscape || isShowingFullScreenVideo(in: window) ? .allButUpsideDown : .portrait
    }

    private func isShowingFullScreenVideo(in window: UIWindow?) -> Bool {
        var vc = window?.rootViewController?.presentedViewController
        while let current = vc {
            // AVKit presenta su propio controlador (AVFullScreenViewController) al ampliar el vídeo.
            if String(describing: type(of: current)).contains("FullScreen") { return true }
            vc = current.presentedViewController
        }
        return false
    }
}

/// Permite girar a horizontal solo mientras se ve un vídeo a pantalla completa.
@MainActor enum OrientationLock {
    static var allowLandscape = false

    static func allowRotation() {
        allowLandscape = true
        refresh()
    }

    private static func refresh() {
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            for window in scene.windows {
                var vc = window.rootViewController
                while let current = vc {
                    current.setNeedsUpdateOfSupportedInterfaceOrientations()
                    vc = current.presentedViewController
                }
            }
        }
    }

    static func backToPortrait() {
        allowLandscape = false
        guard let scene = UIApplication.shared.connectedScenes.first(where: { $0 is UIWindowScene }) as? UIWindowScene
        else { return }
        refresh()
        scene.requestGeometryUpdate(.iOS(interfaceOrientations: .portrait))
    }
}

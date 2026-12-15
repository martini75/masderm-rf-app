import SwiftUI
import SwiftData
import Brand

@main
struct MasdermRFApp: App {
    private let brand = BrandTheme(config: ContentLoader.brand)

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(\.brand, brand)
                .tint(brand.coral)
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
    var body: some View {
        TabView {
            Tab("Hoy", systemImage: "sun.max") { TodayView() }
            Tab("Calendario", systemImage: "calendar") { PlanCalendarView() }
            Tab("Progreso", systemImage: "chart.line.uptrend.xyaxis") { ProgressScreen() }
            Tab("Aprende", systemImage: "book") { LearnView() }
            Tab("Perfil", systemImage: "person") { ProfileView() }
        }
    }
}

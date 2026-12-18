// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MasdermKit",
    defaultLocalization: "es",
    platforms: [.iOS(.v18), .macOS(.v15), .watchOS(.v11)],
    products: [
        .library(name: "DeviceKnowledge", targets: ["DeviceKnowledge"]),
        .library(name: "PlanEngine", targets: ["PlanEngine"]),
        .library(name: "SessionPlayer", targets: ["SessionPlayer"]),
        .library(name: "Brand", targets: ["Brand"]),
        .library(name: "Reminders", targets: ["Reminders"]),
        .library(name: "Updates", targets: ["Updates"]),
    ],
    targets: [
        // Conocimiento del manual como datos estáticos (sin UI).
        .target(name: "DeviceKnowledge"),
        // Motor de reglas puro: genera y valida planes. Nunca supera los límites del manual.
        .target(name: "PlanEngine", dependencies: ["DeviceKnowledge"]),
        // Máquina de estados del temporizador, fiel al aparato al segundo.
        .target(name: "SessionPlayer", dependencies: ["DeviceKnowledge", "PlanEngine"]),
        // Tokens de marca (BrandConfig). La parte SwiftUI solo compila en plataformas Apple.
        .target(name: "Brand"),
        // Qué recordatorios programar a partir del plan. Solo lee el plan, nunca lo cambia.
        .target(name: "Reminders", dependencies: ["PlanEngine", "DeviceKnowledge"]),
        // Actualizaciones por aire: contenido descargado y aviso de compilación nueva. Sin UI.
        .target(name: "Updates"),

        .testTarget(name: "DeviceKnowledgeTests", dependencies: ["DeviceKnowledge"]),
        .testTarget(name: "PlanEngineTests", dependencies: ["PlanEngine", "DeviceKnowledge"]),
        .testTarget(name: "UpdatesTests", dependencies: ["Updates"]),
        .testTarget(name: "SessionPlayerTests", dependencies: ["SessionPlayer", "PlanEngine", "DeviceKnowledge"]),
        .testTarget(name: "RemindersTests", dependencies: ["Reminders", "PlanEngine", "DeviceKnowledge"]),
    ],
    swiftLanguageModes: [.v6]
)

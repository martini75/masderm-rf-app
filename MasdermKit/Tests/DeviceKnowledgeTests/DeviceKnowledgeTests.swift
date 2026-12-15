import Testing
@testable import DeviceKnowledge

@Suite("Conocimiento del aparato (manual)")
struct DeviceKnowledgeTests {
    @Test func sieteFuncionesEnElOrdenDelAparato() {
        #expect(DeviceFunction.allCases.map(\.rawValue) == ["CLEAN", "IMPORT", "RF", "EYE", "EMS", "JAW", "COOL"])
        #expect(DeviceFunction.clean.next == .importing)
        #expect(DeviceFunction.cool.next == nil)
    }

    @Test func gruposDeLimite() {
        #expect(DeviceFunction.allCases.filter(\.usesRadiofrequency) == [.clean, .importing, .rf, .eye])
        #expect(DeviceFunction.allCases.filter { $0.limitGroup == .nonRadiofrequency } == [.ems, .jaw])
        #expect(DeviceFunction.cool.limitGroup == .cool)
    }

    @Test func coolNoVibraNiTieneNiveles() {
        #expect(!DeviceFunction.cool.vibrates)
        #expect(!DeviceFunction.cool.hasLevels)
        #expect(DeviceFunction.allCases.filter { !$0.vibrates } == [.cool])
    }

    @Test func tiemposDelAparato() {
        #expect(DeviceSpec.functionDurationSeconds == 240)
        #expect(DeviceSpec.halfwayBeepSeconds == 120)
        #expect(DeviceSpec.autoOffSeconds == 60)
        #expect(DeviceSpec.levels == 1...3)
        #expect(DeviceSpec.firstBootFunction == .clean)
    }

    @Test func limitesDeSeguridad() {
        #expect(SafetyLimits.maxSessionSeconds == 20 * 60)
        #expect(SafetyLimits.maxRadiofrequencySeconds == 8 * 60)
        #expect(SafetyLimits.maxNonRadiofrequencySeconds == 8 * 60)
        #expect(SafetyLimits.maxCoolSeconds == 4 * 60)
        #expect(SafetyLimits.maxSessionsPerDay == 1)
    }

    @Test func productosRecomendados() {
        #expect(DeviceFunction.clean.recommendedProductID == "rf-cleanmas")
        #expect(DeviceFunction.eye.recommendedProductID == "rf-eyemas")
        #expect(DeviceFunction.jaw.recommendedProductID == "rf-facial-cream")
        #expect(DeviceFunction.cool.recommendedProductID == nil)
    }

    @Test func cuestionarioCompleto() {
        #expect(Contraindication.allCases.count == 8)
        #expect(Contraindication.allCases.allSatisfy { $0.question.hasSuffix("?") })
    }
}

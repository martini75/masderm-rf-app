import XCTest

/// Flujo básico: onboarding → Hoy. Los tests de reglas están en MasdermKit.
final class SessionFlowUITests: XCTestCase {
    func testOnboardingLlegaAHoy() {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest-reset"]
        app.launch()
        let name = app.textFields["¿Cómo te llamas?"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap(); name.typeText("Prueba")
        app.buttons["onboarding.next"].tap()
        app.switches["Firmeza"].tap()
        for _ in 0..<4 { app.buttons["onboarding.next"].tap() }
        app.buttons["onboarding.next"].tap()
        XCTAssertTrue(app.tabBars.buttons["Hoy"].waitForExistence(timeout: 5))
    }
}

import XCTest

/// Flujos básicos en el simulador. Los tests de reglas están en MasdermKit.
final class SessionFlowUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-uitest-reset", "-AppleLanguages", "(es)", "-AppleLocale", "es_ES"]
        app.launch()
    }

    private func completeOnboarding() {
        let name = app.textFields.firstMatch
        XCTAssertTrue(name.waitForExistence(timeout: 60))
        let next = app.buttons["onboarding.next"]
        let goal = app.switches["Firmeza"]
        // En un simulador recién creado el primer uso del teclado muestra su presentación encima
        // y se come el texto o el toque: se repite hasta pasar de pantalla.
        for _ in 0..<4 where !goal.exists {
            if !next.isEnabled {
                name.tap()
                name.typeText("Prueba\n")
            }
            next.tap()
            _ = goal.waitForExistence(timeout: 5)
        }
        if !goal.exists { screenshot("fallo en la bienvenida") }
        XCTAssertTrue(goal.exists)
        // El interruptor está en el borde derecho de la fila.
        goal.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        for _ in 0..<5 { app.buttons["onboarding.next"].tap() }
        XCTAssertTrue(app.tabBars.buttons["Hoy"].waitForExistence(timeout: 10))
    }

    /// La primera sesión pide permiso de avisos: se rechaza.
    private func dismissNotificationPrompt() {
        let alert = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        if alert.waitForExistence(timeout: 8) { alert.buttons.element(boundBy: 0).tap() }
    }

    private func screenshot(_ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    func testOnboardingLlegaAHoy() {
        completeOnboarding()
    }

    /// Interrumpir, cerrar, retomar y terminar una sesión no pierde el progreso.
    func testSesionInterrumpidaConservaElProgreso() {
        completeOnboarding()
        // Según el día del plan toca sesión o descanso con COOL opcional.
        let start = app.buttons["today.start"]
        (start.waitForExistence(timeout: 3) ? start : app.buttons["Hacer COOL"]).tap()
        app.buttons["session.start"].tap()
        dismissNotificationPrompt()

        let deviceOff = app.buttons["session.deviceOff"]
        XCTAssertTrue(deviceOff.waitForExistence(timeout: 5))
        sleep(3)
        screenshot("1 en marcha")
        deviceOff.tap()
        XCTAssertTrue(app.buttons["session.resume"].waitForExistence(timeout: 5))
        screenshot("2 aparato apagado")

        app.buttons["session.close"].tap()
        let keep = app.buttons["Guardar y seguir más tarde"]
        XCTAssertTrue(keep.waitForExistence(timeout: 5))
        screenshot("3 cerrar")
        keep.tap()

        let resume = app.buttons["today.resume"]
        XCTAssertTrue(resume.waitForExistence(timeout: 5))
        screenshot("4 a medias en Hoy")
        resume.tap()
        XCTAssertTrue(app.buttons["session.resume"].waitForExistence(timeout: 5))
        app.buttons["session.finish"].tap()
        XCTAssertTrue(app.staticTexts["Sesión parcial"].waitForExistence(timeout: 5)
                      || app.staticTexts["SESIÓN PARCIAL"].exists)
        screenshot("5 registro parcial")
        app.buttons["session.close"].tap()

        XCTAssertTrue(app.staticTexts["Sesión de hoy hecha"].waitForExistence(timeout: 5))
        app.tabBars.buttons["Progreso"].tap()
        let partial = app.staticTexts.containing(NSPredicate(format: "label CONTAINS[c] 'Parcial'")).firstMatch
        XCTAssertTrue(partial.waitForExistence(timeout: 5))
        screenshot("6 historial")
    }
}

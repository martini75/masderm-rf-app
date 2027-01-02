import XCTest

/// Arranque y ayudas comunes.
class UITestCase: XCTestCase {
    fileprivate var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-uitest-reset", "-AppleLanguages", "(es)", "-AppleLocale", "es_ES"]
        app.launch()
    }

    fileprivate func completeOnboarding(capturing: Bool = false) {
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
        for step in 1...5 {
            if capturing {
                sleep(1)
                screenshot("b\(step) bienvenida")
            }
            app.buttons["onboarding.next"].tap()
        }
        XCTAssertTrue(app.tabBars.buttons["Hoy"].waitForExistence(timeout: 10))
    }

    /// La primera vez se pide permiso de avisos: el primer botón lo rechaza y el segundo lo acepta.
    fileprivate func dismissNotificationPrompt(allow: Bool = false) {
        let alert = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        if alert.waitForExistence(timeout: 8) { alert.buttons.element(boundBy: allow ? 1 : 0).tap() }
    }

    /// Con `wholeScreen` sale también lo que pinta iOS fuera de la app (Live Activity, avisos).
    fileprivate func screenshot(_ name: String, wholeScreen: Bool = false) {
        let shot = XCTAttachment(screenshot: wholeScreen ? XCUIScreen.main.screenshot() : app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

}

/// Flujos básicos en el simulador. Los tests de reglas están en MasdermKit.
final class SessionFlowUITests: UITestCase {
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

    /// Los anillos distinguen los planes en curso, en pausa, completados y sin empezar.
    func testAnillosDeLosPlanes() {
        app.terminate()
        app.launchArguments.append("-uitest-planes")
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Progreso"].waitForExistence(timeout: 60))
        app.tabBars.buttons["Progreso"].tap()
        let ring = { (id: String) in self.app.buttons["plan.ring.\(id)"] }
        XCTAssertTrue(ring("firmness").waitForExistence(timeout: 5))
        XCTAssertTrue(ring("firmness").label.contains("En curso"), ring("firmness").label)
        XCTAssertTrue(ring("initiation").label.contains("Completado"), ring("initiation").label)
        XCTAssertTrue(ring("official").label.contains("En pausa"), ring("official").label)
        XCTAssertTrue(ring("eyeContour").label.contains("Sin empezar"), ring("eyeContour").label)
        let boxes = app.descendants(matching: .any).matching(identifier: "stat.box").allElementsBoundByIndex
        XCTAssertEqual(boxes.count, 3)
        XCTAssertEqual(boxes.first?.label, "31 días de 84")
        XCTAssertEqual(boxes.last?.label, "11 de 36 sesiones")
        for box in boxes { XCTAssertEqual(box.frame.height, boxes[0].frame.height, accuracy: 1) }
        XCTAssertEqual(app.staticTexts["progress.elsewhere"].label, "Con otros planes llevas 20 sesiones de tratamiento.")
        XCTAssertEqual(app.staticTexts["progress.cool"].label, "También has hecho 2 noches de COOL con este plan.")
        screenshot("a1 anillos en Progreso")

        app.tabBars.buttons["Calendario"].tap()
        let change = app.buttons["calendar.changePlan"]
        XCTAssertTrue(change.waitForExistence(timeout: 5))
        for _ in 0..<5 where !change.isHittable { app.swipeUp() }
        change.tap()
        let official = app.descendants(matching: .any)["plan.row.official"].firstMatch
        XCTAssertTrue(official.waitForExistence(timeout: 5))
        sleep(1)
        screenshot("a2 anillos al cambiar de plan")
        official.tap()
        let resume = app.buttons["plan.choose"]
        XCTAssertTrue(resume.waitForExistence(timeout: 5))
        XCTAssertTrue(resume.label.lowercased().contains("continuar"), resume.label)
        for _ in 0..<5 where !resume.isHittable { app.swipeUp() }
        resume.tap()
        app.tabBars.buttons["Progreso"].tap()
        XCTAssertTrue(ring("official").waitForExistence(timeout: 5))
        XCTAssertTrue(ring("official").label.contains("En curso, 14 de 36"), ring("official").label)
        XCTAssertTrue(ring("firmness").label.contains("En pausa"), ring("firmness").label)
        // La caja cuenta lo mismo que el anillo al retomar un plan.
        XCTAssertTrue(app.descendants(matching: .any)["14 de 36 sesiones"].exists)
        // Elegido, pero sin ninguna sesión hecha: todavía no cuenta días.
        XCTAssertTrue(app.staticTexts["progress.notStarted"].exists)
        screenshot("a3 plan elegido sin empezar")
    }

    /// El anillo de la semana se llena con las sesiones hechas y se cierra con 3.
    func testAnilloDeLaSemana() {
        let week = app.descendants(matching: .any)["today.week"].firstMatch
        for (done, text) in [(1, "1 de 3 sesiones"), (3, "¡Semana completada!")] {
            app.terminate()
            app.launchArguments = app.launchArguments.filter { !$0.hasPrefix("-uitest-semana") && $0 != "-uitest-planes" }
                + ["-uitest-planes", "-uitest-semana-\(done)"]
            app.launch()
            XCTAssertTrue(week.waitForExistence(timeout: 60))
            XCTAssertTrue(week.label.contains(text), week.label)
            sleep(1)
            screenshot("s\(done) semana en Hoy")
        }
    }

    /// Posponer desde el calendario mueve la sesión y se puede deshacer.
    func testPosponerDesdeElCalendarioYDeshacer() {
        completeOnboarding()
        screenshot("p1 Hoy")
        app.tabBars.buttons["Calendario"].tap()
        let session = app.buttons["calendar.session"].firstMatch
        if !session.waitForExistence(timeout: 5) { app.buttons["calendar.nextMonth"].tap() }
        XCTAssertTrue(session.waitForExistence(timeout: 5))
        let label = session.label
        session.tap()
        let postpone = app.buttons["calendar.postpone"]
        XCTAssertTrue(postpone.waitForExistence(timeout: 5))
        for _ in 0..<4 where !postpone.isHittable { app.swipeUp() }
        postpone.tap()

        let pick = app.buttons["postpone.pick"]
        XCTAssertTrue(pick.waitForExistence(timeout: 5))
        screenshot("p2 opciones")
        pick.tap()
        XCTAssertTrue(app.buttons["postpone.night"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["postpone.unavailable"].firstMatch.isEnabled)
        screenshot("p3 elegir noche")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["postpone.tomorrow"].waitForExistence(timeout: 5))
        app.buttons["postpone.tomorrow"].tap()

        let undo = app.buttons["postpone.undo"]
        XCTAssertTrue(undo.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons.matching(identifier: "calendar.session").allElementsBoundByIndex.contains { $0.label == label })
        for _ in 0..<4 where !undo.isHittable { app.swipeUp() }
        screenshot("p4 pospuesta")
        undo.tap()
        XCTAssertTrue(undo.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons.matching(identifier: "calendar.session").allElementsBoundByIndex.contains { $0.label == label })
    }

    /// «Más tarde hoy» sin permiso de avisos lo dice en pantalla.
    func testMasTardeHoySinPermisoLoDice() throws {
        completeOnboarding()
        let postpone = app.buttons["today.postpone"]
        guard postpone.waitForExistence(timeout: 5) else { throw XCTSkip("Hoy no toca nada en el plan") }
        for _ in 0..<4 where !postpone.isHittable { app.swipeUp() }
        postpone.tap()
        let later = app.buttons["postpone.later"]
        if later.waitForExistence(timeout: 5) {
            screenshot("t1 más tarde hoy")
            later.tap()
            dismissNotificationPrompt()
        }
        XCTAssertTrue(app.buttons["Abrir los ajustes"].waitForExistence(timeout: 10))
        screenshot("t2 sin permiso")
    }
}

/// «Antes y ahora» y cierre del plan, con el plan ya avanzado.
final class PlanResultUITests: UITestCase {
    private func launch(_ name: String) {
        app.terminate()
        app.launchArguments.append("-uitest-caso-\(name)")
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Hoy"].waitForExistence(timeout: 60))
    }

    private func tap(_ id: String) {
        let button = app.buttons[id].firstMatch
        // En un formulario, lo que queda más abajo no existe hasta que se desliza.
        _ = button.waitForExistence(timeout: 5)
        for _ in 0..<5 where !button.exists || !button.isHittable { app.swipeUp() }
        XCTAssertTrue(button.exists, id)
        button.tap()
    }

    private func change(_ scale: String) -> XCUIElement {
        app.descendants(matching: .any)["skin.change.\(scale)"].firstMatch
    }

    private func rate(_ firmness: Int, _ radiance: Int) {
        XCTAssertTrue(app.buttons["skin.firmness.1"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["skin.save"].isEnabled, "No debe haber ninguna respuesta puesta")
        tap("skin.firmness.\(firmness)")
        XCTAssertFalse(app.buttons["skin.save"].isEnabled)
        tap("skin.radiance.\(radiance)")
        tap("skin.save")
    }

    func testPuntoDePartidaConLasPreguntasDelPlan() {
        completeOnboarding()
        // Con el objetivo «Firmeza» se propone ese plan.
        tap("today.skin")
        XCTAssertTrue(app.buttons["skin.firmness.2"].waitForExistence(timeout: 5))
        app.buttons["skin.firmness.2"].tap()
        sleep(1)
        screenshot("q1 punto de partida")
        app.buttons["Ahora no"].tap()
        XCTAssertTrue(app.buttons["today.skin"].waitForNonExistence(timeout: 5))
    }

    func testSemana8ComparaConElDia1() {
        launch("semana8")
        sleep(1)
        screenshot("q2 aviso en Hoy")
        tap("today.skin")
        rate(4, 3)
        XCTAssertTrue(app.staticTexts["Tu piel, 8 semanas después"].waitForExistence(timeout: 5))
        XCTAssertTrue(change("firmness").label.contains("La ves más firme que el primer día"), change("firmness").label)
        XCTAssertTrue(change("radiance").label.contains("La ves igual que el primer día"), change("radiance").label)
        sleep(1)
        screenshot("q3 antes y ahora")
        app.buttons["Cerrar"].tap()
        XCTAssertTrue(app.buttons["today.skin"].waitForNonExistence(timeout: 5))
        app.tabBars.buttons["Progreso"].tap()
        tap("progress.compare")
        XCTAssertTrue(change("firmness").waitForExistence(timeout: 5))
    }

    func testSinPuntoDePartidaNoInventaUnaComparacion() {
        launch("sin-inicio")
        tap("today.skin")
        rate(3, 4)
        XCTAssertTrue(app.staticTexts["Tu primer registro"].waitForExistence(timeout: 5))
        XCTAssertFalse(change("firmness").label.contains("Día 1"))
        sleep(1)
        screenshot("q4 sin punto de partida")
    }

    /// La última sesión enseña el plan completado, y desde ahí se empieza el siguiente.
    func testCompletarElPlanYEmpezarMantenimiento() {
        launch("ultima")
        tap("today.alreadyDone")
        // El nivel del aparato y la valoración se preguntan por separado, y la valoración no lleva números.
        // Lo que no se ve puede no existir: cada cosa se busca cuando le toca estar en pantalla.
        let level = app.descendants(matching: .any)["feedback.level"].firstMatch
        for _ in 0..<4 where !level.exists { app.swipeUp() }
        XCTAssertTrue(level.exists)
        let good = app.buttons["feedback.comfort.5"]
        for _ in 0..<4 where !(good.exists && good.isHittable) { app.swipeUp() }
        XCTAssertEqual(good.label, "Muy agradable")
        good.tap()
        XCTAssertTrue(good.isSelected)
        sleep(1)
        screenshot("r1 registro")
        tap("past.save")
        XCTAssertTrue(app.staticTexts["closing.completed"].waitForExistence(timeout: 10))
        sleep(1)
        screenshot("q5 completado sin valorar")
        tap("closing.skin")
        rate(4, 4)
        XCTAssertTrue(change("firmness").waitForExistence(timeout: 5))
        sleep(1)
        screenshot("q6 plan completado")
        tap("closing.next")
        XCTAssertTrue(app.buttons["next.confirm"].waitForExistence(timeout: 5))
        sleep(1)
        screenshot("q7 siguiente paso")
        tap("next.confirm")
        XCTAssertTrue(app.staticTexts["closing.completed"].waitForNonExistence(timeout: 5))
        XCTAssertFalse(app.buttons["closing.next"].exists)
        app.tabBars.buttons["Progreso"].tap()
        XCTAssertTrue(app.buttons["plan.ring.firmness"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["plan.ring.firmness"].label.contains("Completado"))
        XCTAssertTrue(app.buttons["plan.ring.maintenance"].label.contains("En curso"))
    }

    func testFaltanSesionesAlAcabarYSePuedeSeguir() {
        launch("faltan")
        let card = app.descendants(matching: .any)["today.closing"].firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        XCTAssertTrue(card.label.contains("Te faltan 5 sesiones"), card.label)
        sleep(1)
        screenshot("q8 faltan sesiones")
        tap("closing.next")
        tap("next.pause")
        sleep(1)
        screenshot("q9 elegir pausa")
        tap("next.confirm")
        dismissNotificationPrompt()
        XCTAssertTrue(app.buttons["closing.resume"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.descendants(matching: .any)["today.week"].firstMatch.exists, "En pausa no se piden sesiones")
        screenshot("q10 en pausa")
        app.terminate()
        app.launch()
        tap("closing.continue")
        XCTAssertTrue(card.waitForNonExistence(timeout: 5))
        app.tabBars.buttons["Progreso"].tap()
        XCTAssertTrue(app.buttons["plan.ring.firmness"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["plan.ring.firmness"].label.contains("En curso, 31 de 36"))
    }
}

/// Capturas de las pantallas que no recorren las demás pruebas, para comparar el aspecto
/// al cambiar de versión de Xcode o de iOS.
final class ScreenTourUITests: UITestCase {
    func testRecorridoPorLasPantallas() {
        completeOnboarding(capturing: true)
        app.terminate()
        app.launchArguments.append("-uitest-planes")
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Hoy"].waitForExistence(timeout: 60))
        sleep(2)
        screenshot("r1 Hoy")
        app.swipeUp()
        sleep(1)
        screenshot("r2 Hoy abajo")

        app.tabBars.buttons["Calendario"].tap()
        sleep(1)
        screenshot("r3 Calendario")

        app.tabBars.buttons["Aprende"].tap()
        XCTAssertTrue(app.navigationBars["Aprende"].waitForExistence(timeout: 5))
        sleep(1)
        screenshot("r4 Aprende")
        XCTAssertTrue(app.searchFields.firstMatch.isHittable, "El buscador del manual no está a la vista")
        app.cells.element(boundBy: 0).tap()
        sleep(1)
        screenshot("r5 sección del manual")
        XCTAssertTrue(app.navigationBars.buttons.firstMatch.isHittable, "No se puede volver atrás")

        app.tabBars.buttons["Perfil"].tap()
        XCTAssertTrue(app.navigationBars["Perfil"].waitForExistence(timeout: 5))
        sleep(1)
        screenshot("r6 Perfil")
        let delete = app.buttons["Borrar todos mis datos"]
        for _ in 0..<5 where !delete.exists || !delete.isHittable { app.swipeUp() }
        delete.tap()
        XCTAssertTrue(app.buttons["Borrar todo"].waitForExistence(timeout: 5))
        sleep(1)
        screenshot("r7 confirmar borrado")

        // Lo mismo sin la banda «Hay una versión nueva», que no vuelve a salir al cerrarla.
        app.launch()
        let closeBanner = app.buttons["Cerrar aviso"].firstMatch
        if closeBanner.waitForExistence(timeout: 10) { closeBanner.tap() }
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Aprende"].waitForExistence(timeout: 60))
        sleep(3)
        app.tabBars.buttons["Aprende"].tap()
        XCTAssertTrue(app.navigationBars["Aprende"].waitForExistence(timeout: 5))
        sleep(1)
        screenshot("r8 Aprende sin banda")
        XCTAssertTrue(app.searchFields.firstMatch.isHittable, "El buscador del manual no está a la vista")
    }

    /// La cuenta atrás de la sesión sigue a la vista al salir de la app.
    func testLiveActivityAlSalirDeLaApp() {
        completeOnboarding()
        let start = app.buttons["today.start"]
        (start.waitForExistence(timeout: 3) ? start : app.buttons["Hacer COOL"]).tap()
        app.buttons["session.start"].tap()
        dismissNotificationPrompt()
        XCTAssertTrue(app.buttons["session.deviceOff"].waitForExistence(timeout: 5))
        sleep(2)
        XCUIDevice.shared.press(.home)
        sleep(3)
        screenshot("l1 isla dinámica", wholeScreen: true)

        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let progress = springboard.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS 'Función 1 de'")).firstMatch
        for _ in 0..<3 where !progress.exists {
            springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.04)).press(forDuration: 2)
            _ = progress.waitForExistence(timeout: 3)
        }
        screenshot("l2 isla ampliada", wholeScreen: true)
        XCTAssertTrue(progress.exists, "La cuenta atrás no sale en la isla dinámica")
        XCUIDevice.shared.press(.home)
        sleep(2)
        openNotificationCenter()
        screenshot("l3 pantalla bloqueada", wholeScreen: true)
        XCTAssertTrue(progress.exists, "La cuenta atrás no sale en la pantalla bloqueada")
    }

    /// Al terminar y registrar la sesión no queda su último paso en la pantalla bloqueada.
    func testLiveActivitySeQuitaAlTerminarLaSesion() {
        app.terminate()
        app.launchArguments.append("-uitest-rapido")
        app.launch()
        completeOnboarding()
        let start = app.buttons["today.start"]
        (start.waitForExistence(timeout: 3) ? start : app.buttons["Hacer COOL"]).tap()
        app.buttons["session.start"].tap()
        dismissNotificationPrompt()
        // Entre funciones, el minuto de apagado dura 1 segundo: se sigue siempre con «Continuar».
        let register = app.switches["Rojez"]
        let next = app.buttons["session.continue"]
        for _ in 0..<60 where !register.exists {
            if next.exists { next.tap() }
            sleep(1)
        }
        XCTAssertTrue(register.exists, "La sesión no ha llegado al registro")
        app.buttons["session.close"].tap()
        XCTAssertTrue(app.staticTexts["Sesión de hoy hecha"].waitForExistence(timeout: 5))

        XCUIDevice.shared.press(.home)
        sleep(2)
        openNotificationCenter()
        screenshot("l4 pantalla bloqueada al terminar", wholeScreen: true)
        let step = XCUIApplication(bundleIdentifier: "com.apple.springboard").descendants(matching: .any)
            .matching(NSPredicate(format: "label MATCHES '.*Función [0-9]+ de [0-9]+.*'")).firstMatch
        XCTAssertFalse(step.exists, "El último paso sigue en la pantalla bloqueada")
    }

    /// El centro de notificaciones enseña la Live Activity igual que la pantalla bloqueada.
    private func openNotificationCenter() {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.005))
            .press(forDuration: 0.1, thenDragTo: springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.8)))
        sleep(2)
    }
}

/// Necesita que el permiso de avisos esté sin preguntar: en CI va aparte, con la app recién instalada.
final class LaterTonightUITests: UITestCase {
    func testMasTardeHoyProgramaElAvisoYSePuedeQuitar() throws {
        completeOnboarding()
        let postpone = app.buttons["today.postpone"]
        guard postpone.waitForExistence(timeout: 5) else { throw XCTSkip("Hoy no toca nada en el plan") }
        for _ in 0..<4 where !postpone.isHittable { app.swipeUp() }
        postpone.tap()
        XCTAssertTrue(app.buttons["postpone.later"].waitForExistence(timeout: 5))
        app.buttons["postpone.later"].tap()
        dismissNotificationPrompt(allow: true)

        // La hora se lee del aviso que ha quedado programado en el sistema.
        let remove = app.buttons["Quitar el aviso"]
        XCTAssertTrue(remove.waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["today.start"].exists)
        // Sigue ahí al volver a la app, aunque los recordatorios estén desactivados.
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(remove.waitForExistence(timeout: 5))
        sleep(2)
        XCTAssertTrue(remove.exists)
        remove.tap()
        XCTAssertTrue(remove.waitForNonExistence(timeout: 5))
    }
}

/// Abrir la app tocando un recordatorio. Los avisos los manda `ci/pruebas_avisos.sh` mientras corren las pruebas.
final class OpenFromReminderUITests: UITestCase {
    private var springboard: XCUIApplication { XCUIApplication(bundleIdentifier: "com.apple.springboard") }

    private func allowReminders() {
        completeOnboarding()
        app.tabBars.buttons["Perfil"].tap()
        let toggle = app.switches["Recordarme las sesiones"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        dismissNotificationPrompt(allow: true)
    }

    /// Toca el aviso con Ajustes delante, no con la pantalla de inicio: allí un toque que no acierte
    /// en el aviso puede abrir la app por su icono, y entonces la prueba no comprueba nada.
    private func tapReminder() {
        XCUIApplication(bundleIdentifier: "com.apple.Preferences").launch()
        let banner = springboard.descendants(matching: .any)["NotificationShortLookView"].firstMatch
        for _ in 0..<5 where app.state != .runningForeground {
            XCTAssertTrue(banner.waitForExistence(timeout: 40), "No ha llegado el recordatorio")
            // Mientras baja, el aviso todavía no se puede tocar.
            sleep(1)
            // Por posición y no con `banner.tap()`, que falla si el aviso ya se ha quitado.
            springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1)).tap()
            _ = app.wait(for: .runningForeground, timeout: 10)
        }
    }

    private func assertStaysOpen() {
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 20), "La app no se ha abierto")
        sleep(5)
        XCTAssertEqual(app.state, .runningForeground, "La app se ha cerrado al abrirla desde el recordatorio")
    }

    func testAbrirDesdeElRecordatorioEnSegundoPlano() {
        allowReminders()
        tapReminder()
        assertStaysOpen()
    }

    func testAbrirDesdeElRecordatorioConLaAppCerrada() {
        allowReminders()
        app.terminate()
        tapReminder()
        assertStaysOpen()
    }
}

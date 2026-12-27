import UserNotifications
import XCTest
@testable import MasdermRF

@MainActor
final class NotificationServiceTests: XCTestCase {
    /// iOS cierra la app si, al tocar un aviso, se le responde fuera del hilo principal. En el simulador
    /// el cierre no salta siempre, así que aquí se mira directamente en qué hilo llega la respuesta.
    func testAlTocarUnAvisoRespondeEnElHiloPrincipal() throws {
        // No tiene inicializador público. Sin acción de posponer equivale a tocar el aviso.
        let response = try XCTUnwrap(class_createInstance(UNNotificationResponse.self, 0) as? UNNotificationResponse)
        let delegate: any UNUserNotificationCenterDelegate = NotificationService.shared
        nonisolated(unsafe) let answered = expectation(description: "Responde a iOS")
        nonisolated(unsafe) let onMainThread = expectation(description: "Responde en el hilo principal")
        delegate.userNotificationCenter?(.current(), didReceive: response) { @Sendable in
            if Thread.isMainThread { onMainThread.fulfill() }
            answered.fulfill()
        }
        wait(for: [answered, onMainThread], timeout: 10)
    }
}

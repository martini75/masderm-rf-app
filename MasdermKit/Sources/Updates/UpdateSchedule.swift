import Foundation

/// Cuándo toca preguntar si hay novedades.
///
/// La app pregunta al abrirse y cada vez que vuelve a primer plano, igual que Ferdinands.
/// «Volver a primer plano» pasa muchas veces por hora (contestar un mensaje y volver ya
/// cuenta), así que se frena: como mucho una vez cada cinco minutos. Las novedades siguen
/// llegando en minutos, no en días, sin gastar batería ni datos de más.
public enum UpdateSchedule {
    /// Cada cuánto se pregunta, como mucho.
    public static let interval: TimeInterval = 5 * 60

    public static func isDue(lastCheck: Date?, now: Date, interval: TimeInterval = interval) -> Bool {
        guard let lastCheck else { return true }
        return now.timeIntervalSince(lastCheck) >= interval
    }
}

import Foundation
import DeviceKnowledge
import PlanEngine

/// Sesión empezada y sin registrar. Se guarda en cada paso, así no se pierde el progreso
/// aunque se cierre la sesión o la app.
public struct SessionSnapshot: Codable, Equatable, Sendable {
    /// Fecha real del segundo 0 del reloj de la sesión.
    public var startedAt: Date
    /// Día del plan al que corresponde. nil si no es del plan.
    public var planDay: LocalDay?
    public var player: SessionPlayer

    /// Pasada la noche, margen desde el inicio para no cortar una sesión empezada justo antes de las 04:00.
    public static let resumeGraceSeconds: Double = 3 * 60 * 60

    public init(startedAt: Date, planDay: LocalDay?, player: SessionPlayer) {
        self.startedAt = startedAt
        self.planDay = planDay
        self.player = player
    }

    private func seconds(at date: Date) -> Double { max(0, date.timeIntervalSince(startedAt)) }

    /// El estado puesto al día. Si la app se cerró con una función en marcha, se da por aplicada
    /// hasta su final: es lo prudente para los límites de radiofrecuencia y el descanso.
    public func updated(at date: Date) -> SessionSnapshot {
        var copy = self
        _ = copy.player.update(now: seconds(at: date))
        return copy
    }

    public func appliedBlocks(at date: Date) -> [AppliedBlock] {
        updated(at: date).player.appliedBlocks(now: seconds(at: date))
    }

    /// Solo se retoma la misma noche: es la misma sesión del día y sus límites de tiempo.
    public func canResume(at date: Date, calendar: Calendar = .current) -> Bool {
        LocalDay.night(of: startedAt, calendar: calendar) == LocalDay.night(of: date, calendar: calendar)
            || date.timeIntervalSince(startedAt) < Self.resumeGraceSeconds
    }

    /// Cuenta para el descanso y para el límite de 1 sesión al día aunque no esté registrada.
    public func performed(at date: Date, calendar: Calendar = .current) -> PerformedSession {
        PerformedSession(night: .night(of: startedAt, calendar: calendar),
                         isFullSession: appliedBlocks(at: date).contains { $0.function != .cool })
    }
}

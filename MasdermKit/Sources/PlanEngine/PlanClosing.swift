import DeviceKnowledge

/// Cómo ha acabado el plan actual. nil mientras sigue en marcha.
public enum PlanClosing: Hashable, Sendable {
    /// Se han hecho todas las sesiones.
    case completed
    /// Se han acabado las semanas y quedan sesiones. `weeks` es nil si hay que empezarlo entero.
    case unfinished(sessions: Int, weeks: Int?)

    /// - Parameter plans: todos los planes empezados, el actual primero.
    public init?(plans: [Plan], tonight: LocalDay) {
        // Sin sesiones: el aparato está bloqueado por una contraindicación.
        guard let plan = plans.first, !plan.sessions.isEmpty else { return nil }
        let progress = PlanProgress(of: plan.templateID, in: plans)
        if progress.status == .completed {
            self = .completed
        } else if tonight > plan.end {
            self = .unfinished(sessions: progress.target - progress.done, weeks: progress.remainingWeeks)
        } else {
            return nil
        }
    }
}

public extension PlanTemplate {
    /// Plan que se propone al completar este. Nunca pide más sesiones por semana que el que se acaba.
    /// - Parameter goal: plan del objetivo elegido en la bienvenida, para después de Iniciación.
    func nextStep(goal: PlanTemplateID?) -> PlanTemplateID {
        switch id {
        case .initiation: goal.flatMap { $0 == .initiation ? nil : $0 } ?? .official
        case .coolOnly: .coolOnly
        default: .maintenance
        }
    }
}

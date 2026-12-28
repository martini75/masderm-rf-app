/// Sesiones de la semana en curso (de lunes a domingo): es lo que llena el anillo semanal.
///
/// Con un plan de tratamiento cuentan las sesiones completas y el anillo tiene 3 tramos; con Solo COOL, las
/// noches de COOL y 7 tramos. Nunca pide más de lo que hay en el plan, que ya respeta los límites del manual.
public struct WeekProgress: Hashable, Sendable {
    public var done: Int
    /// Tramos del anillo. 0 si esta semana no toca nada (por ejemplo, el plan empieza el lunes).
    public var target: Int
    /// Próxima noche del plan en la que toca una sesión de las que cuentan.
    public var next: LocalDay?
    public var countsCool: Bool

    public var isComplete: Bool { target > 0 && done >= target }

    /// - Parameter performed: lo hecho de verdad, con cualquier plan: cambiar de plan no vacía la semana.
    public init(plan: Plan, performed: [PerformedSession], tonight: LocalDay) {
        let monday = tonight.adding(days: 1 - tonight.isoWeekday)
        let week = monday...monday.adding(days: 6)
        let coolPlan = plan.templateID == .coolOnly
        let doneNights = Set(performed.filter { week.contains($0.night) && ($0.isFullSession || coolPlan) }.map(\.night))
        let counted = plan.sessions.filter { ($0.recipe.isFullSession || coolPlan) && $0.status != .done }
        // Las pospuestas a otra semana siguen contando en esta: con 2 de 3 el anillo no se cierra.
        // Las que se han cambiado por COOL para descansar la piel ya no se piden.
        let open = counted.filter { week.contains($0.day) && !doneNights.contains($0.day) }.count
        done = doneNights.count
        target = min(PlanTemplate.template(plan.templateID).sessionsPerWeek, done + open)
        next = counted.first { $0.status == .planned && $0.day >= tonight && !doneNights.contains($0.day) }?.day
        countsCool = coolPlan
        done = min(done, target)
    }
}

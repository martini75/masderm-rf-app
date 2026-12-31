/// Lo que la usuaria valora de su piel, de 1 a 5. En todas, 5 es lo mejor.
public enum SkinScale: String, Codable, Sendable, CaseIterable, Identifiable {
    case firmness, wrinkles, oval, eyeContour, radiance
    public var id: String { rawValue }
}

public extension PlanTemplate {
    /// Dos preguntas por plan: lo que se trabaja con él y la luminosidad.
    var skinScales: [SkinScale] {
        switch id {
        case .antiWrinkle: [.wrinkles, .radiance]
        case .ovalAndNeck: [.oval, .radiance]
        case .eyeContour: [.eyeContour, .radiance]
        case .official, .initiation, .firmness, .maintenance, .coolOnly: [.firmness, .radiance]
        }
    }

    /// Semanas en que se vuelve a preguntar. Iniciación es demasiado corta para comparar.
    var skinReviewWeeks: [Int] { defaultWeeks < 12 ? [] : [4, 8, 12] }
}

/// Una valoración guardada en el diario de piel.
public struct SkinRecord: Hashable, Sendable {
    public var day: LocalDay
    public var scores: [SkinScale: Int]

    public init(day: LocalDay, scores: [SkinScale: Int]) {
        self.day = day
        self.scores = scores
    }
}

/// «Antes y ahora» del plan actual: cuándo toca preguntar y qué se puede comparar.
/// Son percepciones de la usuaria: aquí no se saca ninguna conclusión sobre el aparato.
public struct SkinJourney: Sendable {
    public struct Change: Hashable, Sendable, Identifiable {
        public var scale: SkinScale
        /// nil si solo hay un registro.
        public var before: Int?
        public var now: Int
        public var id: SkinScale { scale }
    }

    public let template: PlanTemplate
    /// Semanas del plan ya cumplidas, contando las hechas antes de dejarlo si se ha retomado.
    public let completedWeeks: Int
    /// Primer registro del plan. nil si no hay ninguno.
    public let baseline: SkinRecord?
    /// Último registro del plan. nil si no hay ninguno.
    public let latest: SkinRecord?
    /// El primer registro es de cuando se empezó el plan, y no de semanas después.
    public let baselineIsDayOne: Bool

    private let plan: Plan
    private let tonight: LocalDay

    /// Un registro de hasta una semana antes sirve como punto de partida, por ejemplo el del final del plan anterior.
    private static let margin = 7

    /// - Parameters:
    ///   - plans: todos los planes empezados, el actual primero.
    ///   - records: el diario de piel, del más antiguo al más reciente.
    public init?(plans: [Plan], records: [SkinRecord], tonight: LocalDay) {
        guard let plan = plans.first else { return nil }
        self.plan = plan
        self.tonight = tonight
        template = PlanTemplate.template(plan.templateID)
        let scales = template.skinScales
        let first = PlanProgress.rounds(of: plan.templateID, in: plans).last?.first ?? plan
        let firstDay = first.startedOn ?? first.start
        let usable = records.filter { r in
            r.day >= firstDay.adding(days: -Self.margin) && scales.allSatisfy { r.scores[$0] != nil }
        }
        // Si se corrige el mismo día, vale lo último.
        baseline = usable.first.flatMap { f in usable.last { $0.day == f.day } }
        latest = usable.last
        baselineIsDayOne = baseline.map { $0.day < firstDay.adding(days: Self.margin) } ?? false
        completedWeeks = Self.completedWeeks(of: plan, template, on: tonight)
    }

    private static func completedWeeks(of plan: Plan, _ template: PlanTemplate, on day: LocalDay) -> Int {
        guard plan.startedOn != nil else { return 0 }
        // Se cuenta desde el final: así un plan retomado sigue por la semana en que se dejó.
        let left = max(0, day.days(to: plan.end) + 1)
        return min(max(0, template.defaultWeeks - (left + 6) / 7), template.defaultWeeks)
    }

    /// Primer día en que ya se han cumplido esas semanas.
    private func reached(_ week: Int) -> LocalDay {
        plan.end.adding(days: 1 - (template.defaultWeeks - week) * 7)
    }

    /// Semana por la que toca preguntar ahora (0 = punto de partida) o nil si no toca.
    /// - Parameter skipped: última semana por la que la usuaria ha dicho «Ahora no».
    public func pendingReview(skipped: Int?) -> Int? {
        guard !template.skinReviewWeeks.isEmpty else { return nil }
        let week = template.skinReviewWeeks.last { $0 <= completedWeeks } ?? 0
        if let skipped, week <= skipped { return nil }
        guard let latest else { return week }
        return week == 0 || latest.day >= reached(week) ? nil : week
    }

    /// Al completar el plan: falta valorar cómo se ve la piel al final.
    public var needsFinalRecord: Bool {
        guard !template.skinReviewWeeks.isEmpty else { return false }
        guard let latest else { return true }
        let lastDone = plan.sessions.last { $0.status == .done }?.day ?? tonight
        return latest.day < lastDone.adding(days: -Self.margin)
    }

    /// Hay dos registros de días distintos.
    public var canCompare: Bool {
        guard let baseline, let latest else { return false }
        return baseline.day < latest.day
    }

    public var changes: [Change] {
        guard let latest else { return [] }
        return template.skinScales.compactMap { scale in
            latest.scores[scale].map { Change(scale: scale, before: canCompare ? baseline?.scores[scale] : nil, now: $0) }
        }
    }

    /// Próxima semana en que se volverá a preguntar.
    public var nextReviewWeek: Int? { template.skinReviewWeeks.first { $0 > completedWeeks } }
}

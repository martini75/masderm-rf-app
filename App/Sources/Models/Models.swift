import Foundation
import SwiftData
import DeviceKnowledge
import PlanEngine
import Reminders
import SessionPlayer

// Modelo de datos mínimo del prompt maestro (sección 7).
// Las 7 funciones y sus reglas NO son entidades: viven en DeviceKnowledge.

enum Goal: String, Codable, CaseIterable, Identifiable {
    case firmness, wrinkles, oval, eyeContour, radiance, maintenance
    var id: String { rawValue }
    var title: String {
        switch self {
        case .firmness: "Firmeza"
        case .wrinkles: "Arrugas"
        case .oval: "Óvalo facial"
        case .eyeContour: "Contorno de ojos"
        case .radiance: "Luminosidad"
        case .maintenance: "Mantenimiento"
        }
    }
    var suggestedTemplate: PlanTemplateID {
        switch self {
        case .firmness: .firmness
        case .wrinkles: .antiWrinkle
        case .oval: .ovalAndNeck
        case .eyeContour: .eyeContour
        case .radiance, .maintenance: .official
        }
    }
}

enum SkinType: String, Codable, CaseIterable, Identifiable {
    case dry, normal, combination, oily
    var id: String { rawValue }
    var title: String {
        switch self {
        case .dry: "Seca"
        case .normal: "Normal"
        case .combination: "Mixta"
        case .oily: "Grasa"
        }
    }
}

@Model
final class UserProfile {
    var name: String
    var goalsRaw: [String]
    var skinTypeRaw: String
    var sensitiveSkin: Bool
    var usesRetinoidsOrAcids: Bool
    var contraindicationsRaw: [String]
    var contraindicationsAnsweredAt: Date
    var lastAestheticProcedure: Date?
    var ownedProductIDs: [String]
    var preferredHour: Int
    /// Minuto del recordatorio. Con valor por defecto para que SwiftData migre solo.
    var preferredMinute: Int = 0
    var preferredWeekdays: [Int]
    /// Recordatorio el día que toca sesión, a la hora habitual.
    var remindersEnabled: Bool = false
    var onboardingCompleted: Bool

    init(name: String = "", goals: [Goal] = [], skinType: SkinType = .normal) {
        self.name = name
        self.goalsRaw = goals.map(\.rawValue)
        self.skinTypeRaw = skinType.rawValue
        self.sensitiveSkin = false
        self.usesRetinoidsOrAcids = false
        self.contraindicationsRaw = []
        self.contraindicationsAnsweredAt = .now
        self.lastAestheticProcedure = nil
        self.ownedProductIDs = []
        self.preferredHour = 21
        self.preferredWeekdays = [1, 3, 5]
        self.onboardingCompleted = false
    }

    var goals: [Goal] {
        get { goalsRaw.compactMap(Goal.init(rawValue:)) }
        set { goalsRaw = newValue.map(\.rawValue) }
    }

    var reminderPreferences: ReminderPreferences {
        ReminderPreferences(enabled: remindersEnabled, hour: preferredHour, minute: preferredMinute)
    }

    var contraindications: Set<Contraindication> {
        get { Set(contraindicationsRaw.compactMap(Contraindication.init(rawValue:))) }
        set { contraindicationsRaw = newValue.map(\.rawValue).sorted() }
    }

    var eligibility: Eligibility {
        Eligibility(contraindications: contraindications,
                    lastAestheticProcedure: lastAestheticProcedure.map { LocalDay($0) })
    }

    /// Volver a preguntar cada 6 meses.
    var needsContraindicationRecheck: Bool {
        let limit = Calendar.current.date(byAdding: .month, value: SafetyLimits.contraindicationRecheckMonths,
                                          to: contraindicationsAnsweredAt) ?? .distantFuture
        return Date.now >= limit
    }
}

@Model
final class DeviceRecord {
    var purchaseDate: Date?
    var serialNumber: String?
    var lastLevelByFunction: [String: Int]
    var usedSecondsSinceCharge: Int
    var lastChargeAt: Date?

    init() {
        lastLevelByFunction = [:]
        usedSecondsSinceCharge = 0
    }
}

@Model
final class StoredPlan {
    var createdAt: Date
    var data: Data
    /// Última sesión pospuesta, para poder deshacerlo. Opcional para que SwiftData migre solo.
    var undoData: Data?
    /// Falso en los planes creados cuando duraban menos de 12 semanas: `PlanLengthSync` los alarga una vez.
    var hasFullLength: Bool = false
    /// Pausa elegida al acabar el plan: el día en que se quiere volver.
    var pausedUntil: Date?
    /// Ya se ha enseñado la pantalla de plan completado.
    var closingSeen: Bool = false
    /// Última semana en que se ha dicho «Ahora no» a valorar la piel (0 = punto de partida).
    var skippedSkinWeek: Int?

    init(plan: Plan) {
        hasFullLength = true
        createdAt = .now
        data = (try? JSONEncoder().encode(plan)) ?? Data()
    }

    var plan: Plan? {
        get { try? JSONDecoder().decode(Plan.self, from: data) }
        set { if let newValue, let d = try? JSONEncoder().encode(newValue) { data = d } }
    }
}

extension StoredPlan {
    /// Día de vuelta, mientras dura la pausa.
    var pauseEnd: LocalDay? {
        pausedUntil.map { LocalDay($0) }.flatMap { $0 > .tonight ? $0 : nil }
    }

    /// Lo que se puede deshacer ahora: la última sesión pospuesta esta noche, si el plan no ha cambiado después.
    var postponeUndo: PostponeUndo? {
        guard let undoData, let undo = try? JSONDecoder().decode(PostponeUndo.self, from: undoData),
              let plan, undo.restored(from: plan, tonight: .tonight) != nil else { return nil }
        return undo
    }

    func postpone(_ day: LocalDay, to night: LocalDay, eligibility: Eligibility) {
        guard let before = plan,
              let after = PlanEngine.postpone(day, to: night, in: before, eligibility: eligibility) else { return }
        undoData = try? JSONEncoder().encode(
            PostponeUndo(day: day, target: night, before: before, after: after, madeOn: .tonight))
        plan = after
    }

    func undoPostpone() {
        guard let undo = postponeUndo else { return }
        plan = undo.before
        undoData = nil
    }
}

@Model
final class SessionLog {
    var date: Date
    var recipeID: String
    var recipeName: String
    @Relationship(deleteRule: .cascade) var runs: [FunctionRun]
    var comfort: Int
    var redness: Bool
    var heat: Bool
    var itching: Bool
    var note: String
    /// Duración prevista. 0 en los registros anteriores a que se guardaran sesiones parciales.
    var plannedSeconds: Int = 0

    init(date: Date = .now, recipe: SessionRecipe) {
        self.date = date
        self.recipeID = recipe.id
        self.recipeName = recipe.name
        self.runs = []
        self.comfort = 4
        self.redness = false
        self.heat = false
        self.itching = false
        self.note = ""
        self.plannedSeconds = recipe.totalSeconds
    }

    var totalSeconds: Int { runs.reduce(0) { $0 + $1.seconds } }
    var isPartial: Bool { totalSeconds < plannedSeconds }
    var hasIrritation: Bool { redness || heat || itching }

    /// Lo que se aplicó de verdad, como sesión del plan.
    var appliedRecipe: SessionRecipe {
        SessionRecipe(id: recipeID, name: recipeName, blocks: runs.map { SessionBlock($0.function, level: $0.level) })
    }

    /// La noche real en que se hizo, para las reglas de descanso.
    var performed: PerformedSession {
        PerformedSession(night: .night(of: date), isFullSession: runs.contains { $0.function != .cool })
    }
}

/// Sesión empezada y aún sin registrar (como mucho hay una). Permite retomarla o cerrarla como parcial.
@Model
final class OpenSession {
    var data: Data

    init(snapshot: SessionSnapshot) {
        data = (try? JSONEncoder().encode(snapshot)) ?? Data()
    }

    var snapshot: SessionSnapshot? {
        get { try? JSONDecoder().decode(SessionSnapshot.self, from: data) }
        set { if let newValue, let d = try? JSONEncoder().encode(newValue) { data = d } }
    }
}

@Model
final class FunctionRun {
    var functionRaw: String
    var level: Int?
    var seconds: Int
    var vibration: Bool
    var productID: String?

    init(function: DeviceFunction, level: Int?, seconds: Int, vibration: Bool = true) {
        functionRaw = function.rawValue
        self.level = level
        self.seconds = seconds
        self.vibration = function.vibrates && vibration
        productID = function.recommendedProductID
    }

    var function: DeviceFunction { DeviceFunction(rawValue: functionRaw) ?? .cool }
}

@Model
final class SkinCheck {
    var date: Date
    var firmness: Int
    var wrinkles: Int
    var radiance: Int
    var hydration: Int
    var irritation: Int
    /// Lo que se ha contestado de verdad, por pregunta. nil en los registros antiguos, que solo preguntaban
    /// firmeza y luminosidad: el resto de campos tenían un valor puesto que no eligió nadie.
    var scoresData: Data?

    init(date: Date = .now, scores: [SkinScale: Int]) {
        self.date = date
        firmness = scores[.firmness] ?? 3
        wrinkles = 3
        radiance = scores[.radiance] ?? 3
        hydration = 3
        irritation = 1
        scoresData = try? JSONEncoder().encode(Dictionary(uniqueKeysWithValues: scores.map { ($0.key.rawValue, $0.value) }))
    }

    var record: SkinRecord {
        var scores: [SkinScale: Int] = [.firmness: firmness, .radiance: radiance]
        if let scoresData, let saved = try? JSONDecoder().decode([String: Int].self, from: scoresData) {
            scores = Dictionary(uniqueKeysWithValues: saved.compactMap { key, value in SkinScale(rawValue: key).map { ($0, value) } })
        }
        return SkinRecord(day: .night(of: date), scores: scores)
    }
}

@Model
final class ProgressPhoto {
    var date: Date
    /// Se guarda en el dispositivo; nunca se sube sin permiso explícito.
    @Attribute(.externalStorage) var imageData: Data

    init(date: Date = .now, imageData: Data) {
        self.date = date
        self.imageData = imageData
    }
}

@Model
final class ProductStock {
    var productID: String
    var openedAt: Date
    var sessionsUsed: Int

    init(productID: String, openedAt: Date = .now) {
        self.productID = productID
        self.openedAt = openedAt
        self.sessionsUsed = 0
    }
}

@Model
final class ChargeEvent {
    var date: Date
    init(date: Date = .now) { self.date = date }
}

enum AppSchema {
    static let models: [any PersistentModel.Type] = [
        UserProfile.self, DeviceRecord.self, StoredPlan.self, SessionLog.self, FunctionRun.self,
        SkinCheck.self, ProgressPhoto.self, ProductStock.self, ChargeEvent.self,
        OpenSession.self,
    ]
}

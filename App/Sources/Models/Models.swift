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

    init(date: Date = .now, firmness: Int = 3, wrinkles: Int = 3, radiance: Int = 3, hydration: Int = 3, irritation: Int = 1) {
        self.date = date
        self.firmness = firmness
        self.wrinkles = wrinkles
        self.radiance = radiance
        self.hydration = hydration
        self.irritation = irritation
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

import Foundation
import SwiftData
import HealthKit

/// 用户自建动作（本地可编辑）
@Model
final class CustomExercise {
    var name: String
    var categoryRaw: String
    var met: Double
    var musclesRaw: [String]
    var steps: String
    var cautions: String
    var usesDistance: Bool
    var createdAt: Date
    var bodyPartRaw: String = BodyPart.fullBody.rawValue
    var equipmentRaw: String = Equipment.none.rawValue
    var recordTypeRaw: String = RecordType.weightReps.rawValue

    init(name: String, category: ExerciseCategory, met: Double, muscles: [Muscle],
         steps: String = "", cautions: String = "", usesDistance: Bool = false) {
        self.name = name
        self.categoryRaw = category.rawValue
        self.met = met
        self.musclesRaw = muscles.map(\.rawValue)
        self.steps = steps
        self.cautions = cautions
        self.usesDistance = usesDistance
        self.createdAt = .now
    }

    var category: ExerciseCategory {
        get { ExerciseCategory(rawValue: categoryRaw) ?? .strength }
        set { categoryRaw = newValue.rawValue }
    }
    var bodyPart: BodyPart {
        get { BodyPart(rawValue: bodyPartRaw) ?? .fullBody }
        set { bodyPartRaw = newValue.rawValue }
    }
    var equipment: Equipment {
        get { Equipment(rawValue: equipmentRaw) ?? .none }
        set { equipmentRaw = newValue.rawValue }
    }
    var recordType: RecordType {
        get { RecordType(rawValue: recordTypeRaw) ?? .weightReps }
        set { recordTypeRaw = newValue.rawValue }
    }
    var muscles: [Muscle] {
        get { musclesRaw.compactMap(Muscle.init(rawValue:)) }
        set { musclesRaw = newValue.map(\.rawValue) }
    }

    var asExercise: Exercise {
        let hk: HKWorkoutActivityType
        switch category {
        case .cardio: hk = .mixedCardio
        case .strength: hk = .traditionalStrengthTraining
        case .flexibility: hk = .flexibility
        case .ball, .daily: hk = .other
        }
        return Exercise(name: name, category: category, met: met, healthType: hk,
                        usesDistance: recordType == .distanceTime, bodyPart: bodyPart, equipment: equipment,
                        recordType: recordType, custom: self)
    }
}

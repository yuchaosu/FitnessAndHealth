import Foundation
import HealthKit

enum SpeedModel: String, Codable { case none, running, walking, cycling }

struct Exercise: Identifiable, Hashable {
    var id: String { name }
    let name: String
    let category: ExerciseCategory
    /// 代谢当量，取自 2011/2024 Compendium of Physical Activities
    let met: Double
    let healthType: HKWorkoutActivityType
    var usesDistance: Bool = false
    var speedModel: SpeedModel = .none
    var isStrength: Bool { category == .strength }
}

enum ExerciseLibrary {
    static let all: [Exercise] = [
        // 有氧
        Exercise(name: "跑步", category: .cardio, met: 9.8, healthType: .running, usesDistance: true, speedModel: .running),
        Exercise(name: "慢跑", category: .cardio, met: 7.0, healthType: .running, usesDistance: true, speedModel: .running),
        Exercise(name: "跑步机", category: .cardio, met: 8.3, healthType: .running, usesDistance: true, speedModel: .running),
        Exercise(name: "快走", category: .cardio, met: 4.3, healthType: .walking, usesDistance: true, speedModel: .walking),
        Exercise(name: "散步", category: .cardio, met: 3.0, healthType: .walking, usesDistance: true, speedModel: .walking),
        Exercise(name: "徒步登山", category: .cardio, met: 6.0, healthType: .hiking, usesDistance: true),
        Exercise(name: "骑行（户外）", category: .cardio, met: 7.5, healthType: .cycling, usesDistance: true, speedModel: .cycling),
        Exercise(name: "动感单车", category: .cardio, met: 8.5, healthType: .cycling),
        Exercise(name: "椭圆机", category: .cardio, met: 5.0, healthType: .elliptical),
        Exercise(name: "划船机", category: .cardio, met: 7.0, healthType: .rowing),
        Exercise(name: "爬楼梯 / 楼梯机", category: .cardio, met: 9.0, healthType: .stairClimbing),
        Exercise(name: "跳绳", category: .cardio, met: 11.0, healthType: .jumpRope),
        Exercise(name: "游泳（自由泳）", category: .cardio, met: 8.3, healthType: .swimming, usesDistance: true),
        Exercise(name: "游泳（蛙泳）", category: .cardio, met: 5.3, healthType: .swimming, usesDistance: true),
        Exercise(name: "HIIT", category: .cardio, met: 8.0, healthType: .highIntensityIntervalTraining),
        Exercise(name: "有氧操 / 跳操", category: .cardio, met: 7.3, healthType: .cardioDance),
        Exercise(name: "开合跳", category: .cardio, met: 8.0, healthType: .highIntensityIntervalTraining),
        Exercise(name: "波比跳", category: .cardio, met: 8.0, healthType: .highIntensityIntervalTraining),
        Exercise(name: "登山跑", category: .cardio, met: 8.0, healthType: .highIntensityIntervalTraining),
        Exercise(name: "跳舞", category: .cardio, met: 5.5, healthType: .socialDance),

        // 力量
        Exercise(name: "力量训练（综合）", category: .strength, met: 5.0, healthType: .traditionalStrengthTraining),
        Exercise(name: "深蹲", category: .strength, met: 5.0, healthType: .traditionalStrengthTraining),
        Exercise(name: "硬拉", category: .strength, met: 6.0, healthType: .traditionalStrengthTraining),
        Exercise(name: "卧推", category: .strength, met: 5.0, healthType: .traditionalStrengthTraining),
        Exercise(name: "哑铃卧推", category: .strength, met: 5.0, healthType: .traditionalStrengthTraining),
        Exercise(name: "俯卧撑", category: .strength, met: 3.8, healthType: .functionalStrengthTraining),
        Exercise(name: "引体向上", category: .strength, met: 8.0, healthType: .traditionalStrengthTraining),
        Exercise(name: "高位下拉", category: .strength, met: 5.0, healthType: .traditionalStrengthTraining),
        Exercise(name: "坐姿划船", category: .strength, met: 5.0, healthType: .traditionalStrengthTraining),
        Exercise(name: "哑铃划船", category: .strength, met: 5.0, healthType: .traditionalStrengthTraining),
        Exercise(name: "杠铃划船", category: .strength, met: 6.0, healthType: .traditionalStrengthTraining),
        Exercise(name: "推举", category: .strength, met: 5.0, healthType: .traditionalStrengthTraining),
        Exercise(name: "哑铃推举", category: .strength, met: 5.0, healthType: .traditionalStrengthTraining),
        Exercise(name: "侧平举", category: .strength, met: 3.5, healthType: .traditionalStrengthTraining),
        Exercise(name: "二头弯举", category: .strength, met: 3.5, healthType: .traditionalStrengthTraining),
        Exercise(name: "三头臂屈伸", category: .strength, met: 3.5, healthType: .traditionalStrengthTraining),
        Exercise(name: "腿举", category: .strength, met: 5.0, healthType: .traditionalStrengthTraining),
        Exercise(name: "弓步蹲", category: .strength, met: 4.0, healthType: .functionalStrengthTraining),
        Exercise(name: "保加利亚分腿蹲", category: .strength, met: 5.0, healthType: .functionalStrengthTraining),
        Exercise(name: "臀桥", category: .strength, met: 3.5, healthType: .functionalStrengthTraining),
        Exercise(name: "罗马尼亚硬拉", category: .strength, met: 5.0, healthType: .traditionalStrengthTraining),
        Exercise(name: "平板支撑", category: .strength, met: 3.8, healthType: .coreTraining),
        Exercise(name: "卷腹", category: .strength, met: 3.8, healthType: .coreTraining),
        Exercise(name: "俄罗斯转体", category: .strength, met: 3.8, healthType: .coreTraining),
        Exercise(name: "壶铃摇摆", category: .strength, met: 9.8, healthType: .functionalStrengthTraining),
        Exercise(name: "双杠臂屈伸", category: .strength, met: 6.0, healthType: .traditionalStrengthTraining),
        Exercise(name: "飞鸟", category: .strength, met: 3.5, healthType: .traditionalStrengthTraining),
        Exercise(name: "面拉", category: .strength, met: 3.5, healthType: .traditionalStrengthTraining),
        Exercise(name: "提踵", category: .strength, met: 3.0, healthType: .traditionalStrengthTraining),

        // 球类
        Exercise(name: "篮球", category: .ball, met: 6.5, healthType: .basketball),
        Exercise(name: "足球", category: .ball, met: 7.0, healthType: .soccer),
        Exercise(name: "羽毛球", category: .ball, met: 5.5, healthType: .badminton),
        Exercise(name: "乒乓球", category: .ball, met: 4.0, healthType: .tableTennis),
        Exercise(name: "网球", category: .ball, met: 7.3, healthType: .tennis),
        Exercise(name: "排球", category: .ball, met: 4.0, healthType: .volleyball),
        Exercise(name: "匹克球", category: .ball, met: 4.5, healthType: .pickleball),

        // 柔韧 / 身心
        Exercise(name: "瑜伽", category: .flexibility, met: 2.8, healthType: .yoga),
        Exercise(name: "流瑜伽", category: .flexibility, met: 4.0, healthType: .yoga),
        Exercise(name: "普拉提", category: .flexibility, met: 3.0, healthType: .pilates),
        Exercise(name: "拉伸", category: .flexibility, met: 2.3, healthType: .flexibility),
        Exercise(name: "泡沫轴放松", category: .flexibility, met: 2.0, healthType: .flexibility),
        Exercise(name: "太极拳", category: .flexibility, met: 3.0, healthType: .taiChi),
        Exercise(name: "拳击 / 搏击", category: .flexibility, met: 7.8, healthType: .boxing),

        // 日常
        Exercise(name: "家务", category: .daily, met: 3.3, healthType: .other),
        Exercise(name: "通勤骑车", category: .daily, met: 6.8, healthType: .cycling, usesDistance: true, speedModel: .cycling),
        Exercise(name: "带娃 / 遛狗", category: .daily, met: 3.0, healthType: .walking),
        Exercise(name: "园艺", category: .daily, met: 3.8, healthType: .other)
    ]

    static func named(_ name: String) -> Exercise? { all.first { $0.name == name } }

    static func byCategory(_ c: ExerciseCategory) -> [Exercise] { all.filter { $0.category == c } }

    /// 从"健康"导入的体能训练类型 → 本地名称与 MET
    static func fromHealth(_ type: HKWorkoutActivityType) -> Exercise {
        if type != .other, let match = all.first(where: { $0.healthType == type }) { return match }
        return Exercise(name: "其他运动", category: .cardio, met: 4.0, healthType: type)
    }
}

import Foundation

struct BodyMetrics: Equatable {
    var sex: Sex
    var age: Int
    var heightCm: Double
    var weightKg: Double

    var bmi: Double {
        let m = heightCm / 100
        return m > 0 ? weightKg / (m * m) : 0
    }

    var bmiCategory: String {
        // 中国成人标准
        switch bmi {
        case ..<18.5: return "偏瘦"
        case ..<24: return "正常"
        case ..<28: return "超重"
        default: return "肥胖"
        }
    }
}

struct MacroTargets: Equatable {
    var calories: Double
    var protein: Double
    var carbs: Double
    var fat: Double
}

enum CalorieCalculator {
    /// 基础代谢（Mifflin-St Jeor 公式），单位 kcal/天
    static func bmr(_ b: BodyMetrics) -> Double {
        let base = 10 * b.weightKg + 6.25 * b.heightCm - 5 * Double(b.age)
        return base + (b.sex == .male ? 5 : -161)
    }

    /// Katch-McArdle 公式（按去脂体重），有体脂率时作参考：370 + 21.6 × 去脂体重
    static func bmrKatchMcArdle(weightKg: Double, bodyFatPercent: Double) -> Double? {
        guard bodyFatPercent > 0, bodyFatPercent < 70 else { return nil }
        return 370 + 21.6 * weightKg * (1 - bodyFatPercent / 100)
    }

    /// 不含刻意运动的每日总消耗
    static func dailyBaseline(_ b: BodyMetrics, activity: ActivityLevel) -> Double {
        bmr(b) * activity.factor
    }

    /// 运动消耗。
    ///
    /// 标准 MET 定义 1 MET ≈ 1 kcal/kg/h，基于"平均人"的静息代谢。
    /// 这里用本人的 BMR（由身高、体重、年龄、性别推算）替换平均值：
    /// 消耗 = MET × (BMR / 24) × 小时数，
    /// 这与 2011 版《身体活动纲要》推荐的"校正 MET"方法等价，对身材偏离平均值的人更准。
    static func exerciseCalories(met: Double, minutes: Double, body: BodyMetrics) -> Double {
        guard met > 0, minutes > 0 else { return 0 }
        let restingPerHour = bmr(body) / 24
        return met * restingPerHour * minutes / 60
    }

    /// 根据配速/速度修正跑步、骑行等的 MET（若提供了距离）
    static func adjustedMET(for exercise: Exercise, minutes: Double, distanceKm: Double) -> Double {
        guard distanceKm > 0, minutes > 0 else { return exercise.met }
        let kmh = distanceKm / (minutes / 60)
        switch exercise.speedModel {
        case .running:
            // ACSM 跑步方程：VO2 = 0.2 × 速度(m/min) + 3.5
            let mPerMin = kmh * 1000 / 60
            return max(6, (0.2 * mPerMin + 3.5) / 3.5)
        case .walking:
            let mPerMin = kmh * 1000 / 60
            return max(2, (0.1 * mPerMin + 3.5) / 3.5)
        case .cycling:
            switch kmh {
            case ..<16: return 4
            case ..<19: return 6.8
            case ..<22: return 8
            case ..<25: return 10
            case ..<30: return 12
            default: return 15.8
            }
        case .none:
            return exercise.met
        }
    }

    /// 根据目标给出每日摄入与三大营养素建议
    static func targets(for profile: UserProfile) -> MacroTargets {
        let body = profile.body
        let baseline = dailyBaseline(body, activity: profile.activity)
        let floor = max(bmr(body), profile.sex == .male ? 1500 : 1200)

        var kcal: Double
        let proteinPerKg: Double
        switch profile.goal {
        case .loseFat:
            kcal = max(floor, baseline - 500)
            proteinPerKg = 1.8
        case .gainMuscle:
            kcal = baseline + 300
            proteinPerKg = 1.8
        case .keepFit:
            kcal = baseline
            proteinPerKg = 1.4
        case .endurance:
            kcal = baseline + 100
            proteinPerKg = 1.4
        }
        if profile.customCalorieTarget > 0 { kcal = profile.customCalorieTarget }

        let protein = proteinPerKg * body.weightKg
        let fatRatio = profile.goal == .endurance ? 0.22 : 0.27
        let fat = kcal * fatRatio / 9
        let carbs = max(0, (kcal - protein * 4 - fat * 9) / 4)
        return MacroTargets(calories: kcal.rounded(), protein: protein.rounded(),
                            carbs: carbs.rounded(), fat: fat.rounded())
    }

    /// 力量训练估计时长：每组约 45 秒做功 + 组间休息
    static func strengthMinutes(sets: Int, restSeconds: Int) -> Double {
        guard sets > 0 else { return 0 }
        return Double(sets) * (45 + Double(restSeconds)) / 60
    }
}

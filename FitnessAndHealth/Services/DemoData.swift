#if DEBUG
import Foundation
import SwiftData

/// 仅调试用：启动参数带 `-seedDemo YES` 时，为空数据库生成约 14 个月的模拟记录，方便预览日历。
/// 不会写入"健康"，Release 构建中不存在。
enum DemoData {
    @MainActor
    static func seedIfRequested(_ context: ModelContext) {
        guard UserDefaults.standard.bool(forKey: "seedDemo") else { return }
        let existing = (try? context.fetchCount(FetchDescriptor<FoodEntry>())) ?? 0
        guard existing == 0 else { return }
        populate(context)
    }

    @MainActor
    static func populate(_ context: ModelContext) {

        let profile: UserProfile
        if let p = try? context.fetch(FetchDescriptor<UserProfile>()).first {
            profile = p
        } else {
            profile = UserProfile(name: "演示", sex: .male, heightCm: 176, weightKg: 78, targetWeightKg: 70, goal: .loseFat)
            context.insert(profile)
        }

        var rng = SystemRandomNumberGenerator()
        let meals: [(MealType, [String], ClosedRange<Double>)] = [
            (.breakfast, ["鸡蛋", "牛奶", "全麦面包", "燕麦片", "肉包子", "豆浆", "香蕉"], 2...3),
            (.lunch, ["米饭", "宫保鸡丁", "西红柿炒鸡蛋", "清炒时蔬", "鱼香肉丝", "黄焖鸡米饭", "牛肉拉面"], 2...3),
            (.dinner, ["米饭", "红烧肉", "麻婆豆腐", "鸡胸肉（熟）", "西兰花", "水煮鱼", "蔬菜沙拉"], 2...3),
            (.snack, ["苹果", "奶茶", "薯片", "混合坚果", "希腊酸奶", "可乐"], 0...1)
        ]
        let workouts = ["跑步", "力量训练（综合）", "深蹲", "卧推", "高位下拉", "椭圆机", "HIIT", "瑜伽", "羽毛球", "罗马尼亚硬拉"]
        let start = Date.now.adding(days: -420).startOfDay
        var weight = 82.0

        for offset in 0...420 {
            let day = start.adding(days: offset)
            if day > .now { break }
            let progress = Double(offset) / 420 // 越往后越自律
            for (meal, pool, countRange) in meals where Double.random(in: 0...1, using: &rng) < 0.92 {
                let count = Int(Double.random(in: countRange.lowerBound...countRange.upperBound + 0.99, using: &rng))
                for _ in 0..<count {
                    let item = FoodDatabase.bestMatch(for: pool.randomElement(using: &rng)!)!
                    let grams = item.servingGrams * Double.random(in: 0.7...(1.5 - progress * 0.4), using: &rng)
                    let n = item.nutrition(grams: grams)
                    let hour = [MealType.breakfast: 8, .lunch: 12, .dinner: 19, .snack: 16][meal]!
                    let date = Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: day)!
                    context.insert(FoodEntry(date: date, meal: meal, name: item.name, grams: grams, calories: n.calories,
                                             protein: n.protein, carbs: n.carbs, fat: n.fat, source: .database))
                }
            }
            if Double.random(in: 0...1, using: &rng) < 0.3 + progress * 0.35 {
                let names = Array(workouts.shuffled(using: &rng).prefix(Int.random(in: 1...2, using: &rng)))
                for name in names {
                    let ex = ExerciseLibrary.named(name)!
                    let minutes = Double(Int.random(in: 20...60, using: &rng))
                    let kcal = CalorieCalculator.exerciseCalories(met: ex.met, minutes: minutes, body: profile.body)
                    let date = Calendar.current.date(bySettingHour: 18, minute: 30, second: 0, of: day)!
                    context.insert(WorkoutRecord(date: date, exerciseName: name, category: ex.category,
                                                 durationMinutes: minutes, met: ex.met, calories: kcal))
                }
            }
            if offset % 3 == 0 {
                weight += Double.random(in: -0.35...0.25, using: &rng)
                context.insert(WeightRecord(date: Calendar.current.date(bySettingHour: 7, minute: 0, second: 0, of: day)!,
                                            weightKg: (weight * 10).rounded() / 10))
            }
        }
        profile.weightKg = (weight * 10).rounded() / 10
        try? context.save()
    }
}
/// Xcode 预览用的内存数据库（不落盘），预览画布中修改代码会实时重绘
@MainActor
enum PreviewData {
    static let container: ModelContainer = {
        let c = try! ModelContainer(for: UserProfile.self, FoodEntry.self, WorkoutRecord.self,
                                    WeightRecord.self, WorkoutPlan.self,
                                    configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        DemoData.populate(c.mainContext)
        return c
    }()

    static var profile: UserProfile {
        try! container.mainContext.fetch(FetchDescriptor<UserProfile>()).first!
    }
}
#endif

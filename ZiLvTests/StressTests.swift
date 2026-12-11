import XCTest
import SwiftData
@testable import ZiLv

/// 压力测试：极端 / 随机输入不崩溃、结果合理；大数据量下统计和搜索够快。
private struct LCG: RandomNumberGenerator {
    var s: UInt64
    mutating func next() -> UInt64 { s = s &* 6364136223846793005 &+ 1442695040888963407; return s }
}

private func assertSane(_ v: Double, _ what: String, file: StaticString = #filePath, line: UInt = #line) {
    XCTAssertTrue(v.isFinite, "\(what) 不是有限数：\(v)", file: file, line: line)
    XCTAssertGreaterThanOrEqual(v, 0, "\(what) 为负：\(v)", file: file, line: line)
}

final class CalorieStressTests: XCTestCase {
    /// 所有性别 × 目的 × 活动水平 × 速度，加上极端身高体重年龄
    func testAllProfileCombinationsGiveSaneTargets() {
        var rng = LCG(s: 42)
        var checked = 0
        let heights: [Double] = [100, 120, 150, 170, 200, 250]
        let weights: [Double] = [25, 30, 45, 70, 120, 200, 300]
        let ages = [10, 14, 18, 30, 60, 90, 120]
        for sex in Sex.allCases {
            for goal in FitnessGoal.allCases {
                for act in ActivityLevel.allCases {
                    for _ in 0..<12 {
                        let age = ages.randomElement(using: &rng)!
                        let p = UserProfile(sex: sex,
                                            birthDate: Calendar.current.date(byAdding: .year, value: -age, to: .now)!,
                                            heightCm: heights.randomElement(using: &rng)!,
                                            weightKg: weights.randomElement(using: &rng)!,
                                            targetWeightKg: weights.randomElement(using: &rng)!,
                                            goal: goal, activity: act)
                        p.weeklyRateKg = ([-1, 0, 0.1, 0.25, 0.5, 1, 5] + goal.rateOptions).randomElement(using: &rng)!
                        let plan = CalorieCalculator.targetPlan(for: p)
                        let t = CalorieCalculator.targets(for: p)
                        for (v, n) in [(plan.calories, "目标热量"), (plan.baseline, "日常消耗"), (t.protein, "蛋白"),
                                       (t.carbs, "碳水"), (t.fat, "脂肪")] { assertSane(v, "\(goal) \(n)") }
                        XCTAssertGreaterThanOrEqual(plan.calories, sex == .male ? 1500 : 1200, "\(sex) \(goal) 目标过低")
                        XCTAssertLessThan(plan.calories, 8000, "\(sex) \(goal) 目标过高")
                        if let w = plan.weeksToGoal { XCTAssertTrue(w.isFinite && w >= 0, "预计周数异常 \(w)") }
                        XCTAssertFalse(CalorieCalculator.explanation(for: p).isEmpty)
                        checked += 1
                    }
                }
            }
        }
        XCTAssertGreaterThan(checked, 500)
    }

    func testExerciseCaloriesExtremes() {
        let body = UserProfile().body
        for met in [-5.0, 0, 0.5, 3, 20, 1000, .infinity, .nan] {
            for minutes in [-10.0, 0, 1, 60, 600, 100_000, .nan] {
                let k = CalorieCalculator.exerciseCalories(met: met, minutes: minutes, body: body)
                XCTAssertFalse(k.isNaN, "MET \(met) × \(minutes) 分钟 → NaN")
                XCTAssertGreaterThanOrEqual(k, 0)
            }
        }
    }
}

final class PlanGeneratorStressTests: XCTestCase {
    /// 所有目的 × 水平 × 天数（含越界）× 时长（含极端）× 有无健身房
    func testEveryOptionCombinationProducesValidWeek() {
        let profile = UserProfile()
        var count = 0
        for goal in FitnessGoal.allCases {
            for lvl in ExperienceLevel.allCases {
                for days in [-1, 0, 1, 2, 3, 4, 5, 6, 7, 10] {
                    for minutes in [0, 10, 30, 60, 90, 180, 600] {
                        for gym in [true, false] {
                            let plan = PlanGenerator.generate(options: PlanOptions(goal: goal, experience: lvl, daysPerWeek: days,
                                                                                   minutesPerSession: minutes, hasGym: gym),
                                                              profile: profile)
                            let ds = plan.days
                            XCTAssertEqual(ds.count, 7)
                            XCTAssertEqual(Set(ds.map(\.weekdayIndex)), Set(0..<7))
                            let training = ds.filter { !$0.isRest }
                            XCTAssertTrue((2...6).contains(training.count), "\(goal) \(days) 天 → \(training.count)")
                            for d in training {
                                XCTAssertFalse(d.exercises.isEmpty, "\(goal) \(d.title) 没有动作")
                                for e in d.exercises {
                                    XCTAssertTrue(e.durationMinutes.isFinite && e.durationMinutes >= 0, "\(goal) \(lvl) \(days)天 \(minutes)分钟 gym=\(gym) \(e.name) → \(e.durationMinutes)")
                                    XCTAssertGreaterThanOrEqual(e.sets, 0)
                                }
                            }
                            count += 1
                        }
                    }
                }
            }
        }
        XCTAssertGreaterThan(count, 1000)
    }
}

final class ParserFuzzTests: XCTestCase {
    private let pieces = ["能量", "蛋白质", "脂肪", "碳水化合物", "钠", "糖", "Calories", "Total Fat", "Protein", "Total Carbohydrate",
                          "Serving size", "每100g", "每份", "NRV%", "kJ", "kcal", "g", "mg", "%", "0", "1", "12.5", "999999", "-3",
                          ".", ",", " ", "\t", "(", ")", "/", "约", "：", ":", "1e309", "NaN", "🍔", "\u{200B}", ""]

    func testNutritionLabelParserRandomLines() {
        var rng = LCG(s: 7)
        for _ in 0..<3000 {
            let lines = (0..<Int.random(in: 0...25, using: &rng)).map { _ in
                (0..<Int.random(in: 0...8, using: &rng)).map { _ in pieces.randomElement(using: &rng)! }.joined()
            }
            let r = NutritionLabelParser.parse(lines: lines)
            for v in [r.per100.kcal, r.per100.protein, r.per100.carbs, r.per100.fat] {
                XCTAssertTrue(v.isFinite, "解析出非有限数：\(lines)")
                XCTAssertGreaterThanOrEqual(v, 0, "解析出负数：\(lines)")
            }
        }
    }

    func testGarbageResponsesThrowInsteadOfCrash() {
        let garbage: [String] = ["", "null", "[]", "{}", "{\"choices\":[]}", "{\"choices\":[{\"message\":{\"content\":\"不是 JSON\"}}]}",
                                 "{\"choices\":[{\"message\":{\"content\":\"{\\\"ingredients\\\":\\\"oops\\\"}\"}}]}",
                                 String(repeating: "[", count: 5000), "\u{0}\u{1}", "{\"product\":{\"nutriments\":\"x\"}}"]
        for g in garbage {
            let d = Data(g.utf8)
            _ = try? FoodAIAnalyzer.parse(data: d, status: 200)
            _ = try? FoodAIAnalyzer.parse(data: d, status: 500)
            _ = try? ExerciseAIAnalyzer.parse(g)
            _ = try? OpenFoodFacts.parse(d, barcode: "123")
            _ = KimiUsageRecord.parse(d, feature: "t", model: "m", effort: nil, seconds: 1)
            XCTAssertNil(WatchCoding.decode(WatchPlanPayload.self, from: d))
            XCTAssertNil(WatchCoding.decode(WatchFinishedSession.self, from: d))
        }
    }

    func testExerciseAnalyzerExtremeValues() throws {
        let json = #"{"bodyPart":"翅膀","equipment":"","recordType":42,"met":1e9,"muscles":["胸","胸","胸","背","肩","腿","臀","核心"],"summary":"","steps":[],"cautions":null,"mistakes":[""]}"#
        if let r = try? ExerciseAIAnalyzer.parse(json) {
            XCTAssertTrue((1...20).contains(r.met))
            XCTAssertLessThanOrEqual(r.muscles.count, 4)
            XCTAssertEqual(Set(r.muscles).count, r.muscles.count)
        }
    }

    func testIngredientUnitSwitchExtremes() {
        let units = ["g", "oz", "lb", "fl oz", "个", "碗"]
        for unitGrams in [0.0, 0.01, 1, 50, 1e6] {
            for amount in [0.0, 0.001, 1, 1e6] {
                var i = Ingredient(name: "测试", variant: "", amount: amount, unit: "g", unitGrams: unitGrams,
                                   per100: Per100(kcal: 100, protein: 10, carbs: 10, fat: 5), source: .custom)
                for u in units + units.reversed() {
                    i.switchUnit(to: u)
                    XCTAssertTrue(i.amount.isFinite && i.amount >= 0, "\(unitGrams) g/单位 换到 \(u) → \(i.amount)")
                    assertSane(i.nutrition.calories, "热量")
                }
                assertSane(i.scaled(0).nutrition.calories, "缩放 0")
            }
        }
    }
}

@MainActor
final class LargeDataPerformanceTests: XCTestCase {
    /// 5 年数据：每天 6 条饮食、1-2 条运动、每周一次体重
    func testStatsOverFiveYearsIsFast() throws {
        let container = try ModelContainer(for: FoodEntry.self, WorkoutRecord.self, WeightRecord.self, UserProfile.self,
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        _ = container
        var rng = LCG(s: 1)
        var foods: [FoodEntry] = [], workouts: [WorkoutRecord] = [], weights: [WeightRecord] = []
        let start = Calendar.current.date(byAdding: .day, value: -5 * 365, to: .now)!
        for d in 0..<(5 * 365) {
            let day = Calendar.current.date(byAdding: .day, value: d, to: start)!
            for m in 0..<6 {
                foods.append(FoodEntry(date: day.addingTimeInterval(Double(m) * 3600 * 3), meal: MealType.allCases[m % MealType.allCases.count],
                                       name: "食物\(m)", grams: 200, calories: Double.random(in: 100...700, using: &rng),
                                       protein: 20, carbs: 40, fat: 10, source: .database))
            }
            for k in 0..<Int.random(in: 1...2, using: &rng) {
                workouts.append(WorkoutRecord(date: day.addingTimeInterval(Double(k) * 7200), exerciseName: k == 0 ? "深蹲" : "跑步",
                                              category: k == 0 ? .strength : .cardio, durationMinutes: 40, met: 5, calories: 300,
                                              sets: 4, reps: 8, weightKg: 60))
            }
            if d % 7 == 0 { weights.append(WeightRecord(date: day, weightKg: 75 - Double(d) / 365)) }
        }
        XCTAssertEqual(foods.count, 5 * 365 * 6)

        let t0 = Date()
        let engine = StatsEngine(foods: foods, workouts: workouts, weights: weights, profile: UserProfile(), exerciseGoal: 300)
        let build = Date().timeIntervalSince(t0)

        let cal = Calendar.mondayFirst
        let t1 = Date()
        var periods = 0
        for y in 0..<5 {
            let yearDate = Calendar.current.date(byAdding: .year, value: -y, to: .now)!
            let s = engine.stats(cal.interval(.year, containing: yearDate))
            assertSane(s.burn, "年消耗"); periods += 1
            for m in 0..<12 {
                let md = Calendar.current.date(byAdding: .month, value: -m, to: yearDate)!
                assertSane(engine.stats(cal.interval(.month, containing: md)).minutes, "月分钟"); periods += 1
            }
        }
        for w in 0..<52 {
            let wd = Calendar.current.date(byAdding: .weekOfYear, value: -w, to: .now)!
            _ = engine.stats(cal.interval(.week, containing: wd)); periods += 1
        }
        let query = Date().timeIntervalSince(t1)
        print("PERF 5 年 \(foods.count) 条饮食 + \(workouts.count) 条运动：建索引 \(String(format: "%.3f", build)) s，\(periods) 个周期统计 \(String(format: "%.3f", query)) s")
        XCTAssertLessThan(build, 2, "建立统计索引太慢")
        XCTAssertLessThan(query / Double(periods), 0.2, "单个周期统计太慢")
    }

    func testFoodSearchIsFast() {
        let queries = ["", "鸡", "鸡蛋", "米饭", "牛", "a", "汉堡", "不存在的食物xyz", "🍔", String(repeating: "鸡", count: 200)]
        let t0 = Date()
        for _ in 0..<20 { for q in queries { _ = FoodDatabase.search(q); _ = FoodDatabase.bestMatch(for: q) } }
        let per = Date().timeIntervalSince(t0) / Double(20 * queries.count)
        print("PERF 食物搜索平均 \(String(format: "%.2f", per * 1000)) ms")
        XCTAssertLessThan(per, 0.05, "食物搜索太慢")
    }
}

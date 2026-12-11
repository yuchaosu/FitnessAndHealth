import XCTest
@testable import FitnessAndHealth

final class CalculationTests: XCTestCase {
    let male = BodyMetrics(sex: .male, age: 30, heightCm: 175, weightKg: 70)

    func testBMR() {
        // 10*70 + 6.25*175 - 5*30 + 5 = 1648.75
        XCTAssertEqual(CalorieCalculator.bmr(male), 1648.75, accuracy: 0.01)
        let female = BodyMetrics(sex: .female, age: 30, heightCm: 160, weightKg: 55)
        XCTAssertEqual(CalorieCalculator.bmr(female), 550 + 1000 - 150 - 161, accuracy: 0.01)
    }

    func testExerciseCaloriesScalesWithBody() {
        let kcal = CalorieCalculator.exerciseCalories(met: 8, minutes: 30, body: male)
        XCTAssertEqual(kcal, 8 * 1648.75 / 24 * 0.5, accuracy: 0.01)
        let heavier = BodyMetrics(sex: .male, age: 30, heightCm: 175, weightKg: 90)
        XCTAssertGreaterThan(CalorieCalculator.exerciseCalories(met: 8, minutes: 30, body: heavier), kcal)
    }

    func testRunningMETFromPace() {
        let run = ExerciseLibrary.named("跑步")!
        // 10 km/h → 166.7 m/min → (0.2*166.7+3.5)/3.5 ≈ 10.5
        XCTAssertEqual(CalorieCalculator.adjustedMET(for: run, minutes: 60, distanceKm: 10), 10.52, accuracy: 0.05)
    }

    func testRecipeParsing() {
        let lines = RecipeParser.parse("鸡胸肉 200g\n两个鸡蛋，米饭1碗；油 1勺\n五花肉半斤\n盐 少许")
        XCTAssertEqual(lines.count, 6)
        XCTAssertEqual(lines[0].matchedFood, "鸡胸肉")
        XCTAssertEqual(lines[0].grams, 200)
        XCTAssertEqual(lines[1].matchedFood, "鸡蛋")
        XCTAssertEqual(lines[1].grams, 100)
        XCTAssertEqual(lines[2].matchedFood, "米饭")
        XCTAssertEqual(lines[2].grams, 150)
        XCTAssertEqual(lines[3].matchedFood, "食用油")
        XCTAssertEqual(lines[3].grams, 10)
        XCTAssertEqual(lines[4].matchedFood, "五花肉")
        XCTAssertEqual(lines[4].grams, 250)
        XCTAssertEqual(lines[5].matchedFood, "盐")
    }

    func testChineseNumbers() {
        XCTAssertEqual(RecipeParser.parseNumber("十二"), 12)
        XCTAssertEqual(RecipeParser.parseNumber("两"), 2)
        XCTAssertEqual(RecipeParser.parseNumber("一半"), 1.5)
        XCTAssertEqual(RecipeParser.parseNumber("半"), 0.5)
    }

    func testPlanGeneration() {
        let profile = UserProfile(sex: .male, heightCm: 175, weightKg: 80, targetWeightKg: 72, goal: .loseFat)
        for goal in FitnessGoal.allCases {
            for days in 2...6 {
                let plan = PlanGenerator.generate(
                    options: PlanOptions(goal: goal, experience: .intermediate, daysPerWeek: days,
                                         minutesPerSession: 45, hasGym: days % 2 == 0),
                    profile: profile)
                XCTAssertEqual(plan.days.count, 7)
                XCTAssertEqual(plan.days.filter { !$0.isRest }.count, days, "\(goal) \(days)")
                for d in plan.days where !d.isRest {
                    XCTAssertGreaterThanOrEqual(d.exercises.count, 2, "\(goal) \(days) \(d.title)")
                }
            }
        }
    }

    func testFatLossTargetNeverBelowFloor() {
        let small = UserProfile(sex: .female, heightCm: 150, weightKg: 45, goal: .loseFat)
        let t = CalorieCalculator.targets(for: small)
        XCTAssertGreaterThanOrEqual(t.calories, 1200)
    }
}

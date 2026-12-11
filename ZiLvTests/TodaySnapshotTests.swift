import XCTest
import SwiftData
@testable import ZiLv

@MainActor
final class TodaySnapshotTests: XCTestCase {
    func testSummaryAndLiveActivityState() throws {
        let c = try ModelContainer(for: UserProfile.self, FoodEntry.self, WorkoutRecord.self, WorkoutPlan.self,
                                   configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let p = UserProfile(weightKg: 70)
        c.mainContext.insert(p)
        c.mainContext.insert(FoodEntry(meal: .breakfast, name: "早餐", grams: 300, calories: 500, protein: 30, carbs: 50, fat: 15, source: .database))
        c.mainContext.insert(WorkoutRecord(exerciseName: "跑步", category: .cardio, durationMinutes: 30, met: 9, calories: 300))
        let s = try XCTUnwrap(TodaySummary.make(c.mainContext))
        let target = CalorieCalculator.targets(for: p).calories
        XCTAssertEqual(s.budgetKcal, target + 300, accuracy: 0.1, "默认计入运动")
        XCTAssertEqual(s.remainingKcal, target + 300 - 500, accuracy: 0.1)
        XCTAssertEqual(s.proteinG, 30)
        XCTAssertTrue(s.isToday)
        let back = try XCTUnwrap(WatchCoding.decode(TodaySnapshot.self, from: WatchCoding.encode(s)))
        XCTAssertEqual(back.remainingKcal, s.remainingKcal)
        XCTAssertEqual(back.proteinTargetG, s.proteinTargetG)
        XCTAssertEqual(back.date.timeIntervalSince1970, s.date.timeIntervalSince1970, accuracy: 0.001, "日期经 JSON 往返只有毫秒以下误差")

        let ex = [SessionExercise(exercise: ExerciseLibrary.named("卧推")!, sets: [WorkoutSet(weight: 60, reps: 8, done: true), WorkoutSet(weight: 60, reps: 8)])]
        let st = LiveActivityManager.strengthState(ex, startedAt: .now, restEnd: nil)
        XCTAssertEqual(st.line1, "卧推 · 第 2/2 组")
        XCTAssertEqual(st.progress, 0.5)
    }
}

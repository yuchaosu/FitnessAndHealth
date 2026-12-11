import Foundation
import ActivityKit
import SwiftData

/// 锁屏 / 灵动岛实时活动：训练进行中显示当前动作、组数、休息倒计时
@MainActor
enum LiveActivityManager {
    private static var current: Activity<WorkoutActivityAttributes>?
    private static var lastState: WorkoutActivityAttributes.ContentState?

    static var enabled: Bool { ActivityAuthorizationInfo().areActivitiesEnabled }

    static func update(title: String, state: WorkoutActivityAttributes.ContentState) {
        guard enabled, state != lastState else { return }
        lastState = state
        let content = ActivityContent(state: state, staleDate: nil)
        if let a = current, a.activityState == .active {
            Task { await a.update(content) }
        } else {
            current = try? Activity.request(attributes: WorkoutActivityAttributes(title: title), content: content, pushType: nil)
        }
    }

    static func end() {
        guard let a = current else { return }
        current = nil
        lastState = nil
        Task { await a.end(nil, dismissalPolicy: .immediate) }
    }

    /// iPhone 力量训练的状态
    static func strengthState(_ exercises: [SessionExercise], startedAt: Date, restEnd: Date?) -> WorkoutActivityAttributes.ContentState {
        let (c, cs) = PhoneSessionBridge.current(exercises)
        let total = exercises.reduce(0) { $0 + $1.sets.count }
        let done = exercises.reduce(0) { $0 + $1.sets.filter(\.done).count }
        var line1 = "训练完成，记得结束"
        var line2 = "\(done) 组"
        if exercises.indices.contains(c), exercises[c].sets.indices.contains(cs), done < total {
            let e = exercises[c]
            line1 = "\(e.name) · 第 \(cs + 1)/\(e.sets.count) 组"
            line2 = e.sets[cs].summary(e.recordType) + " · 共完成 \(done)/\(total) 组"
        }
        return .init(kind: "strength", line1: line1, line2: line2, restEnd: restEnd, startedAt: startedAt,
                     progress: total > 0 ? Double(done) / Double(total) : 0)
    }
}

/// 今天的摘要：发给手表（表盘复杂功能）
@MainActor
enum TodaySummary {
    @MainActor
    static func make(_ context: ModelContext, now: Date = .now) -> TodaySnapshot? {
        guard let profile = (try? context.fetch(FetchDescriptor<UserProfile>()))?.first else { return nil }
        let start = Calendar.current.startOfDay(for: now)
        let foods = (try? context.fetch(FetchDescriptor<FoodEntry>(predicate: #Predicate { $0.date >= start }))) ?? []
        let workouts = (try? context.fetch(FetchDescriptor<WorkoutRecord>(predicate: #Predicate { $0.date >= start }))) ?? []
        let t = CalorieCalculator.targets(for: profile)
        let counts = UserDefaults.standard.object(forKey: "ring_counts_exercise") as? Bool ?? true
        let bonus = ActivityEnergy.todayBonus(profile: profile, workouts: workouts,
                                              samples: HealthKitManager.shared.todayEnergySamples, date: now)
        let budget = t.calories + (counts ? workouts.reduce(0) { $0 + $1.calories } + bonus : 0)
        let intake = foods.reduce(0) { $0 + $1.calories }
        let plan = ((try? context.fetch(FetchDescriptor<WorkoutPlan>(predicate: #Predicate { $0.isActive }))) ?? [])
            .max { $0.createdAt < $1.createdAt }
        let day = plan?.day(for: now)
        return TodaySnapshot(date: now, remainingKcal: budget - intake, budgetKcal: budget, intakeKcal: intake,
                             proteinG: foods.reduce(0) { $0 + $1.protein }, proteinTargetG: t.protein,
                             workoutTitle: (day?.isRest ?? true) ? nil : day?.title)
    }
}

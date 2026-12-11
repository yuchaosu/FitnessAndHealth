import Foundation
import SwiftData

/// 与「健康」自动同步（读取部分）：打开 App 和回到前台时执行。写入在各记录保存时自动完成。
@MainActor
enum HealthAutoSync {
    private static let workoutKey = "health_workout_import_last"
    private static let cycleKey = "health_cycle_import_last"
    private static var running = false

    static func run(context: ModelContext, profile: UserProfile, health: HealthKitManager) async {
        guard health.autoSync, health.isAvailable, !running else { return }
        running = true
        defer { running = false }

        // 身高
        if let h = await health.latestHeightCm(), h > 0 { profile.heightCm = h.rounded() }
        // 体重、体脂率、去脂体重（体脂秤等经「健康」同步的称重）
        await BodyImporter.sync(context: context, profile: profile, health: health)
        // 其他设备记录的体能训练
        await importWorkouts(context: context, profile: profile, health: health)
        // 经期记录（每天最多一次）
        if profile.sex == .female {
            let last = UserDefaults.standard.object(forKey: cycleKey) as? Date
            if last.map({ !Calendar.current.isDateInToday($0) }) ?? true {
                _ = await CycleStore.importFromHealth(context)
                UserDefaults.standard.set(Date.now, forKey: cycleKey)
            }
        }
        try? context.save()
    }

    /// 导入其他设备（如 Apple Watch 自带"体能训练"）的记录；本 App 写入的和已导入的按 UUID 跳过。
    /// 首次导入最近 30 天，之后从上次同步前 2 天开始（补上晚到的记录）。
    @discardableResult
    static func importWorkouts(context: ModelContext, profile: UserProfile, health: HealthKitManager) async -> Int {
        let last = UserDefaults.standard.object(forKey: workoutKey) as? Date
        let days = last.map { max(2, Int(Date.now.timeIntervalSince($0) / 86400) + 2) } ?? 30
        let summaries = await health.recentWorkouts(days: min(days, 30))
        let records = (try? context.fetch(FetchDescriptor<WorkoutRecord>())) ?? []
        let existing = Set(records.compactMap(\.healthWorkoutID))
        var count = 0
        for s in summaries where !existing.contains(s.id.uuidString) {
            let ex = ExerciseLibrary.fromHealth(s.type)
            // 设备记录了消耗就用设备值（通常基于心率，更准）；否则按 MET 与身体数据推算
            let kcal = s.calories ?? CalorieCalculator.exerciseCalories(met: ex.met, minutes: s.durationMinutes, body: profile.body)
            context.insert(WorkoutRecord(date: s.start, exerciseName: ex.name, category: ex.category,
                                         durationMinutes: s.durationMinutes, met: ex.met, calories: kcal,
                                         distanceKm: s.distanceKm ?? 0, note: "来自 \(s.sourceName)",
                                         healthWorkoutID: s.id.uuidString, importedFromHealth: true))
            count += 1
        }
        UserDefaults.standard.set(Date.now, forKey: workoutKey)
        return count
    }
}

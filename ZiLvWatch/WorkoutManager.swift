import Foundation
import HealthKit
import Observation

/// 手表上的体能训练：HKWorkoutSession + HKLiveWorkoutBuilder，实时测量心率和活动能量
@MainActor
@Observable
final class WorkoutManager: NSObject {
    /// 结束训练后的结果
    struct Result {
        var workoutUUID: UUID?
        var activeEnergyKcal: Double
        var averageHeartRate: Double?
        var endDate: Date
    }

    var heartRate: Double = 0
    var averageHeartRate: Double = 0
    var activeEnergy: Double = 0
    var isPaused = false
    /// 是否有正在进行的 HealthKit 训练会话
    var isRunning: Bool { session != nil }

    @ObservationIgnored private let store = HKHealthStore()
    @ObservationIgnored private var session: HKWorkoutSession?
    @ObservationIgnored private var builder: HKLiveWorkoutBuilder?

    func requestAuthorization() async {
        guard HKHealthStore.isHealthDataAvailable() else { return }
        let share: Set<HKSampleType> = [HKObjectType.workoutType()]
        let read: Set<HKObjectType> = [HKQuantityType(.heartRate), HKQuantityType(.activeEnergyBurned), HKObjectType.workoutType()]
        try? await store.requestAuthorization(toShare: share, read: read)
    }

    /// 开始训练（室内）
    func start(activityRaw: UInt, at date: Date) async {
        #if DEBUG
        // 截图：`-skipHealthAuth YES` 不启动体能训练会话（避免「健康」授权弹窗）
        if UserDefaults.standard.bool(forKey: "skipHealthAuth") { return }
        #endif
        guard HKHealthStore.isHealthDataAvailable(), session == nil else { return }
        await requestAuthorization()
        let config = HKWorkoutConfiguration()
        config.activityType = HKWorkoutActivityType(rawValue: activityRaw) ?? .traditionalStrengthTraining
        config.locationType = .indoor
        do {
            let s = try HKWorkoutSession(healthStore: store, configuration: config)
            let b = s.associatedWorkoutBuilder()
            b.dataSource = HKLiveWorkoutDataSource(healthStore: store, workoutConfiguration: config)
            attach(s, b)
            s.startActivity(with: date)
            try await b.beginCollection(at: date)
        } catch {
            reset()
        }
    }

    /// App 被系统重新启动后，接回仍在进行的训练会话；接不回来就从现在重新开始一个
    func recover(activityRaw: UInt) async {
        guard HKHealthStore.isHealthDataAvailable(), session == nil else { return }
        let recovered: HKWorkoutSession? = await withCheckedContinuation { cont in
            store.recoverActiveWorkoutSession { s, _ in cont.resume(returning: s) }
        }
        if let recovered {
            attach(recovered, recovered.associatedWorkoutBuilder())
        } else {
            await start(activityRaw: activityRaw, at: .now)
        }
    }

    /// 已进行的时间（不含暂停）；没有会话时返回 nil
    func elapsed(at date: Date) -> TimeInterval? {
        builder?.elapsedTime(at: date)
    }

    func togglePause() {
        guard let session else { return }
        if session.state == .paused { session.resume() } else { session.pause() }
    }

    /// 结束会话并把体能训练保存到"健康"
    func end() async -> Result {
        let now = Date.now
        guard let session, let builder else {
            return Result(workoutUUID: nil, activeEnergyKcal: activeEnergy, averageHeartRate: nil, endDate: now)
        }
        session.end()
        // 等会话进入"已结束"状态（最多约 3 秒）
        for _ in 0..<30 where session.state != .ended {
            try? await Task.sleep(for: .milliseconds(100))
        }
        try? await builder.endCollection(at: now)
        let workout = try? await builder.finishWorkout()
        readStatistics(from: builder)
        let result = Result(workoutUUID: workout?.uuid,
                            activeEnergyKcal: activeEnergy,
                            averageHeartRate: averageHeartRate > 0 ? averageHeartRate : nil,
                            endDate: workout?.endDate ?? now)
        reset()
        return result
    }

    /// 放弃训练：结束会话，不保存
    func discard() {
        session?.end()
        builder?.discardWorkout()
        reset()
    }

    private func attach(_ s: HKWorkoutSession, _ b: HKLiveWorkoutBuilder) {
        session = s
        builder = b
        s.delegate = self
        b.delegate = self
        isPaused = s.state == .paused
        readStatistics(from: b)
    }

    private func reset() {
        session = nil
        builder = nil
        isPaused = false
        heartRate = 0
        averageHeartRate = 0
        activeEnergy = 0
    }

    private func readStatistics(from b: HKLiveWorkoutBuilder) {
        let stats = Self.statistics(from: b)
        apply(stats)
    }

    private func apply(_ stats: (hr: Double?, avg: Double?, kcal: Double?)) {
        if let hr = stats.hr { heartRate = hr }
        if let avg = stats.avg { averageHeartRate = avg }
        if let kcal = stats.kcal { activeEnergy = kcal }
    }

    nonisolated private static func statistics(from b: HKLiveWorkoutBuilder) -> (hr: Double?, avg: Double?, kcal: Double?) {
        let bpm = HKUnit.count().unitDivided(by: .minute())
        let hr = b.statistics(for: HKQuantityType(.heartRate))
        let energy = b.statistics(for: HKQuantityType(.activeEnergyBurned))
        return (hr?.mostRecentQuantity()?.doubleValue(for: bpm),
                hr?.averageQuantity()?.doubleValue(for: bpm),
                energy?.sumQuantity()?.doubleValue(for: .kilocalorie()))
    }
}

extension WorkoutManager: HKWorkoutSessionDelegate {
    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didChangeTo toState: HKWorkoutSessionState,
                                    from fromState: HKWorkoutSessionState, date: Date) {
        Task { @MainActor in self.isPaused = toState == .paused }
    }

    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: Error) {}
}

extension WorkoutManager: HKLiveWorkoutBuilderDelegate {
    nonisolated func workoutBuilderDidCollectEvent(_ workoutBuilder: HKLiveWorkoutBuilder) {}

    nonisolated func workoutBuilder(_ workoutBuilder: HKLiveWorkoutBuilder, didCollectDataOf collectedTypes: Set<HKSampleType>) {
        let stats = Self.statistics(from: workoutBuilder)
        Task { @MainActor in self.apply(stats) }
    }
}

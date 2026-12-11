import Foundation
import SwiftData
import WatchConnectivity
import os

// MARK: - 计划 / 训练 ⇄ 手表数据的转换（纯逻辑，便于测试）

@MainActor
enum WatchPayloadMapper {
    /// 计划中的一个动作 → 手表动作；动作库里找不到的跳过（与 iPhone 上「开始训练」一致）
    static func exercise(_ pe: PlanExercise) -> WatchPlanExercise? {
        guard let ex = ExerciseLibrary.named(pe.name) else { return nil }
        let lower = WatchPlanExercise.leadingNumber(pe.reps)
        let strengthLike = pe.sets > 0
        let defaultRest = ex.isStrength ? (ex.equipment == .bodyweight ? 60 : 90) : 60
        let seconds: Int
        if strengthLike {
            seconds = ex.recordType == .time ? lower : 0
        } else {
            seconds = Int(pe.durationMinutes * 60)
        }
        return WatchPlanExercise(
            name: ex.name,
            recordType: WatchRecordType(rawValue: ex.recordType.rawValue) ?? .time,
            sets: pe.sets,
            reps: strengthLike && ex.recordType != .time ? lower : 0,
            seconds: seconds,
            restSeconds: strengthLike ? (pe.restSeconds > 0 ? pe.restSeconds : defaultRest) : 0,
            met: pe.met,
            isStrength: ex.isStrength,
            weightStep: [.dumbbell, .kettlebell].contains(ex.equipment) ? 1 : 2.5,
            healthActivityRaw: ex.healthType.rawValue,
            prescription: pe.prescription)
    }

    static func day(_ d: PlanDay) -> WatchPlanDay {
        WatchPlanDay(weekdayIndex: d.weekdayIndex, title: d.title, focus: d.focus, isRest: d.isRest,
                     exercises: d.isRest ? [] : d.exercises.compactMap(exercise))
    }

    /// 各动作上次（最近一次已结束的训练）完成的组
    static func previousSets(for names: Set<String>, sessions: [WorkoutSession]) -> [String: [WatchSetDTO]] {
        var result: [String: [WatchSetDTO]] = [:]
        for name in names {
            guard let last = SessionStore.history(of: name, in: sessions).first else { continue }
            result[name] = last.exercise.doneSets.map(dto)
        }
        return result
    }

    static func payload(plan: WorkoutPlan, sessions: [WorkoutSession], now: Date = .now) -> WatchPlanPayload {
        let days = plan.days.map(day)
        let names = Set(days.flatMap { $0.exercises.map(\.name) })
        return WatchPlanPayload(planTitle: plan.title, generatedAt: now, days: days,
                                previousSets: previousSets(for: names, sessions: sessions))
    }

    static func dto(_ s: WorkoutSet) -> WatchSetDTO {
        WatchSetDTO(id: s.id, kind: WatchSetKind(rawValue: s.kind.rawValue) ?? .working, weight: s.weight,
                    reps: s.reps, seconds: s.seconds, distanceKm: s.distanceKm, done: s.done)
    }

    /// 手表结束的训练 → 本地 WorkoutSession（已结束，uid 与手表一致以便去重）
    static func workoutSession(from f: WatchFinishedSession) -> WorkoutSession {
        let exercises: [SessionExercise] = f.exercises.compactMap { fe in
            guard let ex = ExerciseLibrary.named(fe.name) else { return nil }
            var se = SessionExercise(exercise: ex, sets: fe.sets.map { d in
                WorkoutSet(id: d.id, kind: SetKind(rawValue: d.kind.rawValue) ?? .working, weight: d.weight,
                           reps: d.reps, seconds: d.seconds, distanceKm: d.distanceKm, done: d.done)
            })
            se.restSeconds = fe.restSeconds
            return se
        }
        let s = WorkoutSession(title: f.title, exercises: exercises, startedAt: f.startedAt)
        s.uid = f.uid
        s.endedAt = f.endedAt
        return s
    }
}

// MARK: - WatchConnectivity（iPhone 端）

/// 把当前训练计划推送到手表，并接收手表上完成的训练
@MainActor
final class WatchSync: NSObject, WCSessionDelegate {
    static let shared = WatchSync()
    private static let log = Logger(subsystem: "com.ycsu.FitnessAndHealth", category: "WatchSync")

    private var container: ModelContainer?
    private var session: WCSession? { WCSession.isSupported() ? WCSession.default : nil }

    /// App 启动时调用
    func activate(container: ModelContainer) {
        self.container = container
        guard let session, session.delegate == nil else { return }
        session.delegate = self
        session.activate()
    }

    /// 把当前计划和各动作上次的成绩发给手表（只保留最新一份）
    func pushPlan(context: ModelContext) {
        guard let session, session.activationState == .activated, session.isPaired, session.isWatchAppInstalled else { return }
        try? context.save()
        var plans = (try? context.fetch(FetchDescriptor<WorkoutPlan>(predicate: #Predicate { $0.isActive }))) ?? []
        plans.sort { $0.createdAt > $1.createdAt }
        var message: [String: Any] = [:]
        if let plan = plans.first {
            let sessions = (try? context.fetch(FetchDescriptor<WorkoutSession>())) ?? []
            if let data = WatchCoding.encode(WatchPayloadMapper.payload(plan: plan, sessions: sessions)) {
                message[WatchPlanPayload.contextKey] = data
            }
        }
        try? session.updateApplicationContext(message)
    }

    /// 收到手表结束的训练：生成 WorkoutSession 和运动记录（按 uid 去重，重复传输不会多出记录）
    func receive(_ f: WatchFinishedSession, context: ModelContext) {
        let sessions = (try? context.fetch(FetchDescriptor<WorkoutSession>())) ?? []
        guard !sessions.contains(where: { $0.uid == f.uid }) else {
            Self.log.info("手表训练 \(f.uid, privacy: .public) 已存在，跳过")
            return
        }
        let s = WatchPayloadMapper.workoutSession(from: f)
        guard s.doneSetCount > 0 else {
            Self.log.error("手表训练 \(f.uid, privacy: .public) 没有可识别的完成组（动作 \(f.exercises.map(\.name), privacy: .public)），未保存")
            return
        }
        Self.log.info("收到手表训练 \(f.uid, privacy: .public)：\(s.doneSetCount) 组")

        // 如果之前已从"健康"手动导入过手表的这条体能训练，先移除那条，避免重复
        if let hid = f.healthWorkoutUUID {
            let records = (try? context.fetch(FetchDescriptor<WorkoutRecord>())) ?? []
            for r in records where r.healthWorkoutID == hid && r.sessionUID == nil { context.delete(r) }
        }

        context.insert(s)
        let profile = (try? context.fetch(FetchDescriptor<UserProfile>()))?.first ?? UserProfile()
        let health = HealthKitManager.shared
        if let hid = f.healthWorkoutUUID.flatMap(UUID.init(uuidString:)) {
            // 手表已把体能训练写入「健康」：只引用，不重复写入，删除记录时也不删手表的数据
            let measured = f.activeEnergyKcal > 0
                ? MeasuredWorkout(calories: f.activeEnergyKcal, healthWorkoutID: hid,
                                  source: .external("Apple Watch（轻记健康）"), averageHeartRate: f.averageHeartRate)
                : nil
            _ = SessionStore.finish(s, profile: profile, sessions: sessions, context: context, health: health,
                                    measured: measured)
            if measured == nil, let r = (try? context.fetch(FetchDescriptor<WorkoutRecord>()))?.first(where: { $0.sessionUID == s.uid }) {
                r.healthWorkoutID = hid.uuidString
                r.importedFromHealth = true
            }
        } else {
            _ = SessionStore.finish(s, profile: profile, sessions: sessions, context: context, health: health)
        }

        // 标记计划中这一天已完成
        if f.planWeekdayIndex != nil,
           let plan = ((try? context.fetch(FetchDescriptor<WorkoutPlan>(predicate: #Predicate { $0.isActive }))) ?? [])
            .max(by: { $0.createdAt < $1.createdAt }) {
            let key = DayKey.string(from: f.startedAt)
            if !plan.completedDays.contains(key) { plan.completedDays.append(key) }
        }
        try? context.save()
        // 上次成绩变了，重新推送
        pushPlan(context: context)
    }

    // MARK: WCSessionDelegate

    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        Task { @MainActor in self.pushIfPossible() }
    }

    nonisolated func sessionWatchStateDidChange(_ session: WCSession) {
        Task { @MainActor in self.pushIfPossible() }
    }

    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}

    nonisolated func sessionDidDeactivate(_ session: WCSession) {
        // 切换配对的手表后重新激活
        session.activate()
    }

    nonisolated func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        let data = userInfo[WatchFinishedSession.userInfoKey] as? Data
        Self.log.info("didReceiveUserInfo：键 \(Array(userInfo.keys), privacy: .public)")
        Task { @MainActor in
            guard let f = WatchCoding.decode(WatchFinishedSession.self, from: data) else {
                Self.log.error("手表训练数据解码失败（\(data?.count ?? 0) 字节）")
                return
            }
            guard let context = self.container?.mainContext else {
                Self.log.error("收到手表训练时数据库还没准备好")
                return
            }
            self.receive(f, context: context)
        }
    }

    /// 手表在 iPhone 可连接时用 sendMessage 即时发来的训练：处理后回执，手表据此确认送达
    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any],
                             replyHandler: @escaping ([String: Any]) -> Void) {
        let data = message[WatchFinishedSession.userInfoKey] as? Data
        Self.log.info("didReceiveMessage：\(data?.count ?? 0) 字节")
        Task { @MainActor in
            if let f = WatchCoding.decode(WatchFinishedSession.self, from: data), let context = self.container?.mainContext {
                self.receive(f, context: context)
                replyHandler(["ok": true])
            } else {
                Self.log.error("即时消息无法处理（解码失败或数据库未就绪）")
                replyHandler(["ok": false])
            }
        }
    }

    private func pushIfPossible() {
        guard let context = container?.mainContext else { return }
        pushPlan(context: context)
    }
}

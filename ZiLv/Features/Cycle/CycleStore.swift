import Foundation
import SwiftData

/// 经期记录的增删改，以及与「健康」的同步
@MainActor
enum CycleStore {
    /// 从「健康」导入、由其他 App 写入的记录：本 App 不回写也不删除其样本
    static let externalMarker = "external"

    static func allDays(_ context: ModelContext) -> [PeriodDay] {
        (try? context.fetch(FetchDescriptor<PeriodDay>(sortBy: [SortDescriptor(\.date)]))) ?? []
    }

    static func day(on date: Date, _ context: ModelContext) -> PeriodDay? {
        let d = date.startOfDay
        let next = d.adding(days: 1)
        let fd = FetchDescriptor<PeriodDay>(predicate: #Predicate { $0.date >= d && $0.date < next })
        return try? context.fetch(fd).first
    }

    /// 保存某天的记录；内容全空时删除
    static func save(date: Date, flow: FlowLevel, symptoms: [String], note: String, _ context: ModelContext) {
        let existing = day(on: date, context)
        let record = existing ?? PeriodDay(date: date)
        record.flow = flow
        record.symptoms = symptoms
        record.note = note
        if record.isEmpty {
            delete(date: date, context)
            return
        }
        if existing == nil { context.insert(record) }
        try? context.save()
        syncHealth(around: date, edited: record, context)
        Task { @MainActor in await CycleReminders.reschedule(context) }
    }

    static func delete(date: Date, _ context: ModelContext) {
        guard let record = day(on: date, context) else { return }
        let sampleID = record.healthSampleID
        context.delete(record)
        try? context.save()
        Task { @MainActor in await CycleReminders.reschedule(context) }
        Task {
            if let sampleID, sampleID != externalMarker { await CycleHealthSync.shared.deleteSample(id: sampleID) }
            await resync(around: date, edited: nil, context)
        }
    }

    /// 「月经来了」：今天记为中等经量（已有经量则保留）
    static func startPeriod(today: Date = .now, _ context: ModelContext) {
        CycleSettings.endedPeriodStart = nil
        let existing = day(on: today, context)
        let flow = existing.map { $0.flow.isPeriod ? $0.flow : .medium } ?? .medium
        save(date: today, flow: flow, symptoms: existing?.symptoms ?? [], note: existing?.note ?? "", context)
    }

    /// 按实际情况结束本次经期：开始日到结束日之间没记录的日子补成前一天的经量
    /// （否则中间的空档会把一次经期拆成两次，平均经期算短），然后标记已结束。
    static func finishPeriod(on end: Date, _ context: ModelContext) {
        let all = allDays(context)
        guard let start = CyclePredictor(records: all).lastPeriod?.start else { return }
        let endDay = end.startOfDay
        guard endDay >= start else { return }
        var level: FlowLevel = .medium
        var d = start
        while d <= endDay {
            if let r = day(on: d, context), r.flow.isPeriod {
                level = r.flow
            } else {
                let existing = day(on: d, context)
                save(date: d, flow: level == .heavy ? .medium : level, symptoms: existing?.symptoms ?? [],
                     note: existing?.note ?? "", context)
            }
            d = d.adding(days: 1)
        }
        // 结束日之后误记的经量不动；标记本次经期结束
        CycleSettings.endedPeriodStart = start
        Task { @MainActor in await CycleReminders.reschedule(context) }
    }

    /// 「月经结束」：标记当前经期已结束，不再向后预测经期天数
    static func endPeriod(_ predictor: CyclePredictor) {
        CycleSettings.endedPeriodStart = predictor.lastPeriod?.start
    }

    // MARK: - 「健康」

    private static func syncHealth(around date: Date, edited: PeriodDay?, _ context: ModelContext) {
        Task { await resync(around: date, edited: edited, context) }
    }

    /// 重写编辑日及其前后 10 天内「周期开始」标记发生变化的样本
    static func resync(around date: Date, edited: PeriodDay?, _ context: ModelContext) async {
        guard CycleHealthSync.shared.isEnabled else { return }
        let days = allDays(context)
        let starts = Set(CyclePredictor(records: days).periods.map(\.start))
        let lo = date.adding(days: -10), hi = date.adding(days: 10)
        for d in days where d.date >= lo && d.date <= hi && d.healthSampleID != externalMarker {
            let isStart = d.flow.isPeriod && starts.contains(d.date.startOfDay)
            let needs = d === edited
                || (d.flow != .none && d.healthSampleID == nil)
                || (d.flow.isPeriod && d.syncedAsCycleStart != isStart)
            if needs { await CycleHealthSync.shared.sync(d, isCycleStart: isStart) }
        }
        try? context.save()
    }

    /// 从「健康」导入最近 12 个月记录，按日期去重合并。返回新增/更新的天数。
    static func importFromHealth(_ context: ModelContext) async -> Int {
        let imported = await CycleHealthSync.shared.fetchLastYear()
        var changed = 0
        for item in imported {
            if let existing = day(on: item.date, context) {
                // 已有本地记录：仅在本地未记录经量时补上
                guard existing.flow == .none else { continue }
                existing.flow = item.flow
                existing.healthSampleID = item.sampleID ?? externalMarker
                changed += 1
            } else {
                let record = PeriodDay(date: item.date, flow: item.flow)
                record.healthSampleID = item.sampleID ?? externalMarker
                context.insert(record)
                changed += 1
            }
        }
        try? context.save()
        return changed
    }
}

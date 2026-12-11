import Foundation
import SwiftData

/// 从「健康」增量导入体脂秤（如 Renpho）的体重、体脂率、去脂体重
@MainActor
enum BodyImporter {
    private static let lastKey = "body_import_last"

    /// 返回新导入的条数
    @discardableResult
    static func sync(context: ModelContext, profile: UserProfile, health: HealthKitManager, full: Bool = false) async -> Int {
        let last = UserDefaults.standard.object(forKey: lastKey) as? Date
        let since = full || last == nil ? Date.now.adding(days: -365) : last!.addingTimeInterval(-3600)
        let samples = await health.externalBodySamples(since: since)
        guard !samples.isEmpty else { return 0 }

        let existing = (try? context.fetch(FetchDescriptor<WeightRecord>())) ?? []
        let known = Set(existing.compactMap(\.healthSampleID))
        var added = 0
        for s in samples where !known.contains(s.uuid.uuidString) {
            let r = WeightRecord(date: s.date, weightKg: (s.weightKg * 10).rounded() / 10)
            r.healthSampleID = s.uuid.uuidString
            r.importedFromHealth = true
            r.sourceName = s.sourceName
            r.bodyFatPercent = s.bodyFatPercent ?? -1
            r.leanMassKg = s.leanMassKg ?? -1
            context.insert(r)
            added += 1
        }
        // 用最新一次称重更新个人资料（影响基础代谢和饮食目标）
        let all = existing + ((try? context.fetch(FetchDescriptor<WeightRecord>())) ?? [])
        if let latest = all.max(by: { $0.date < $1.date }) {
            profile.weightKg = latest.weightKg
            if latest.bodyFatPercent > 0 { profile.bodyFatPercent = latest.bodyFatPercent }
        }
        UserDefaults.standard.set(Date.now, forKey: lastKey)
        return added
    }
}

import Foundation

/// 一次大模型调用的用量（来自响应里的 usage 字段）
struct KimiUsageRecord: Codable, Identifiable, Hashable {
    var id = UUID()
    var date: Date
    /// 拍照识别 / 建议优化 / 自检
    var feature: String
    var model: String
    var effort: String?
    var promptTokens: Int
    var completionTokens: Int
    /// 输出中用于思考的部分（包含在 completionTokens 里）
    var reasoningTokens: Int
    var seconds: Double
    /// 服务商（旧记录没有，视为 Kimi）
    var provider: String? = nil

    var totalTokens: Int { promptTokens + completionTokens }

    /// 解析 usage：OpenAI 兼容格式（prompt_tokens、completion_tokens、completion_tokens_details.reasoning_tokens）
    /// 或 Claude 格式（input_tokens、output_tokens）
    static func parse(_ data: Data, feature: String, model: String, effort: String?, seconds: Double,
                      provider: AIProvider = .kimi) -> KimiUsageRecord? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let u = json["usage"] as? [String: Any] else { return nil }
        func int(_ v: Any?) -> Int { (v as? Int) ?? (v as? NSNumber)?.intValue ?? 0 }
        let reasoning = int((u["completion_tokens_details"] as? [String: Any])?["reasoning_tokens"])
        let prompt = u["prompt_tokens"] != nil ? int(u["prompt_tokens"]) : int(u["input_tokens"])
        let completion = u["completion_tokens"] != nil ? int(u["completion_tokens"]) : int(u["output_tokens"])
        return KimiUsageRecord(date: .now, feature: feature, model: (json["model"] as? String) ?? model, effort: effort,
                               promptTokens: prompt, completionTokens: completion,
                               reasoningTokens: reasoning, seconds: seconds, provider: provider.rawValue)
    }

    var providerName: String { AIProvider(rawValue: provider ?? "kimi")?.shortName ?? "Kimi" }
}

/// 用量记录：保存最近 200 次调用，按月汇总（只存在本机）
enum KimiUsage {
    private static let key = "kimi_usage_records"

    static var records: [KimiUsageRecord] {
        guard let data = UserDefaults.standard.data(forKey: key) else { return [] }
        return (try? JSONDecoder().decode([KimiUsageRecord].self, from: data)) ?? []
    }

    static func add(_ r: KimiUsageRecord) {
        var all = records
        all.insert(r, at: 0)
        if all.count > 200 { all.removeLast(all.count - 200) }
        UserDefaults.standard.set(try? JSONEncoder().encode(all), forKey: key)
    }

    static func clear() { UserDefaults.standard.removeObject(forKey: key) }

    struct Summary { var calls = 0, prompt = 0, completion = 0, reasoning = 0 }

    static func thisMonth(_ list: [KimiUsageRecord] = records, now: Date = .now) -> Summary {
        let cal = Calendar.current
        return list.filter { cal.isDate($0.date, equalTo: now, toGranularity: .month) }.reduce(into: Summary()) {
            $0.calls += 1
            $0.prompt += $1.promptTokens
            $0.completion += $1.completionTokens
            $0.reasoning += $1.reasoningTokens
        }
    }
}

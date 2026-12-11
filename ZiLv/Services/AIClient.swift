import Foundation

/// Kimi（Moonshot AI）Chat Completions 的通用调用：使用「AI 设置」里的 Key、平台和模型
enum KimiClient {
    /// 纯文本请求，要求返回 JSON 对象；返回模型输出中的 JSON 文本
    static func completeJSON(system: String, user: String, feature: String) async throws -> String {
        let settings = FoodAIAnalyzer()
        guard let apiKey = settings.apiKey, !apiKey.isEmpty else { throw FoodAIError.missingKey }
        var body: [String: Any] = [
            "model": settings.model,
            "messages": [["role": "system", "content": system], ["role": "user", "content": user]],
            "response_format": ["type": "json_object"],
            "max_tokens": 8000
        ]
        if let e = settings.effortParameter { body["reasoning_effort"] = e }
        var request = URLRequest(url: settings.region.endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = 180
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let start = Date.now
        let (data, response) = try await URLSession.shared.data(for: request)
        if let u = KimiUsageRecord.parse(data, feature: feature, model: settings.model, effort: settings.effortParameter,
                                         seconds: Date.now.timeIntervalSince(start)) {
            KimiUsage.add(u)
        }
        return try jsonContent(data: data, status: (response as? HTTPURLResponse)?.statusCode ?? 0)
    }

    /// 平台上当前可用的模型 ID（GET /v1/models，OpenAI 兼容格式 {"data": [{"id": …}]}）
    static func listModels(apiKey: String, region: KimiRegion) async throws -> [String] {
        var request = URLRequest(url: region.modelsURL)
        request.timeoutInterval = 20
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        let (data, response) = try await URLSession.shared.data(for: request)
        return try parseModels(data: data, status: (response as? HTTPURLResponse)?.statusCode ?? 0)
    }

    static func parseModels(data: Data, status: Int) throws -> [String] {
        guard status == 200 else {
            let message = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])
                .flatMap { ($0["error"] as? [String: Any])?["message"] as? String } ?? ""
            throw FoodAIError.http(status, message)
        }
        let list = ((try JSONSerialization.jsonObject(with: data) as? [String: Any])?["data"] as? [[String: Any]]) ?? []
        return list.compactMap { $0["id"] as? String }.sorted()
    }

    /// 从 Chat Completions 响应中取出 choices[0].message.content 里的 JSON 文本（思考过程 reasoning_content 不使用）
    static func jsonContent(data: Data, status: Int) throws -> String {
        guard status == 200 else {
            let message = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])
                .flatMap { ($0["error"] as? [String: Any])?["message"] as? String }
                ?? String(data: data, encoding: .utf8) ?? ""
            throw FoodAIError.http(status, message)
        }
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choice = (json["choices"] as? [[String: Any]])?.first else { throw FoodAIError.emptyResponse }
        if choice["finish_reason"] as? String == "content_filter" { throw FoodAIError.refused }
        guard let content = (choice["message"] as? [String: Any])?["content"] as? String,
              !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw FoodAIError.emptyResponse }
        // 万一模型把 JSON 包在 ``` 代码块里，取第一个 { 到最后一个 }
        var text = content
        if let a = text.firstIndex(of: "{"), let b = text.lastIndex(of: "}"), a < b { text = String(text[a...b]) }
        return text
    }
}

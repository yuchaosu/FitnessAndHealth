import Foundation
import UIKit

struct AIFoodItem: Codable, Identifiable, Hashable {
    var id = UUID()
    var name: String
    var grams: Double
    var calories: Double
    var protein: Double
    var carbs: Double
    var fat: Double

    enum CodingKeys: String, CodingKey {
        case name, grams, calories
        case protein = "protein_g", carbs = "carbs_g", fat = "fat_g"
    }
}

struct AIFoodResult: Codable {
    var dishName: String
    var items: [AIFoodItem]
    var confidence: String
    var notes: String

    enum CodingKeys: String, CodingKey {
        case dishName = "dish_name", items, confidence, notes
    }

    var total: Nutrition {
        items.reduce(Nutrition()) { $0 + Nutrition(calories: $1.calories, protein: $1.protein, carbs: $1.carbs, fat: $1.fat) }
    }
}

enum AIModelOption: String, CaseIterable, Identifiable {
    case opus = "claude-opus-5-5"
    case sonnet = "claude-sonnet-5-5"
    case haiku = "claude-haiku-5-5"
    var id: String { rawValue }
    var title: String {
        switch self {
        case .opus: return "Claude Opus 5.5（最准）"
        case .sonnet: return "Claude Sonnet 5.5（均衡）"
        case .haiku: return "Claude Haiku 5.5（最省）"
        }
    }
}

enum FoodAIError: LocalizedError {
    case missingKey, http(Int, String), refused, emptyResponse, decoding(String)
    var errorDescription: String? {
        switch self {
        case .missingKey: return "还没有设置 Anthropic API Key。请到「我的 → AI 识别设置」中填写。"
        case .http(let code, let msg): return "请求失败（HTTP \(code)）：\(msg)"
        case .refused: return "模型拒绝了这次请求，请换一张照片或改用文字描述。"
        case .emptyResponse: return "模型没有返回结果，请重试。"
        case .decoding(let s): return "无法解析返回结果：\(s)"
        }
    }
}

/// 调用 Claude API 识别食物照片或估算菜谱热量。
/// 只有图片/文字会发送到 Anthropic；记录数据始终保存在本机。
struct FoodAIAnalyzer {
    static let apiKeyAccount = "anthropic_api_key"
    static let modelDefaultsKey = "ai_model"

    var apiKey: String? = KeychainStore.get(FoodAIAnalyzer.apiKeyAccount)
    var model: String = UserDefaults.standard.string(forKey: FoodAIAnalyzer.modelDefaultsKey) ?? AIModelOption.opus.rawValue

    private static let systemPrompt = """
    你是一名注册营养师，擅长中国家常菜和各类餐食的热量估算。
    根据用户提供的食物照片或菜谱/描述，识别每一种食物，估计其可食部分的重量（克），\
    并给出热量（kcal）、蛋白质、碳水化合物、脂肪（克）。
    估算重量时参考餐具大小（标准饭碗约 11-12 cm，盛米饭约 150 g；餐盘约 22-26 cm）。
    中式炒菜要计入烹调用油（一般每份 8-15 g）。数值使用《中国食物成分表》的常见值。
    若照片中不是食物，items 返回空数组并在 notes 中说明。
    dish_name 用简短中文概括这餐；notes 用一两句中文说明估算依据或不确定之处。
    """

    func analyze(image: UIImage, hint: String) async throws -> AIFoodResult {
        let jpeg = Self.prepare(image)
        var text = "请识别这张照片中的食物并估算营养。"
        if !hint.isEmpty { text += "\n补充说明：\(hint)" }
        let content: [[String: Any]] = [
            ["type": "image", "source": ["type": "base64", "media_type": "image/jpeg",
                                         "data": jpeg.base64EncodedString()]],
            ["type": "text", "text": text]
        ]
        return try await send(content: content)
    }

    func analyze(recipe: String, servings: Double, eatenPortions: Double) async throws -> AIFoodResult {
        let text = """
        下面是一道菜的菜谱或配料表（整锅共 \(servings.cleanString) 人份，我吃了 \(eatenPortions.cleanString) 份）。
        请逐项估算每种配料的重量和营养，然后把 items 中每项的克数与营养都换算成"我吃的那部分"。

        \(recipe)
        """
        return try await send(content: [["type": "text", "text": text]])
    }

    private func send(content: [[String: Any]]) async throws -> AIFoodResult {
        guard let apiKey, !apiKey.isEmpty else { throw FoodAIError.missingKey }

        var body: [String: Any] = [
            "model": model,
            "max_tokens": 16000,
            "system": Self.systemPrompt,
            "messages": [["role": "user", "content": content]],
            "output_config": [
                "effort": "medium",
                "format": ["type": "json_schema", "schema": Self.schema]
            ]
        ]
        var request = URLRequest(url: URL(string: "https://api.anthropic.com/v1/messages")!)
        request.httpMethod = "POST"
        request.timeoutInterval = 300
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue("2026-10-21", forHTTPHeaderField: "anthropic-version")
        if model != AIModelOption.haiku.rawValue {
            // 若主模型因安全分类器拒绝，服务端自动换用合适的后备模型重试
            body["fallbacks"] = "default"
            request.setValue("server-side-fallback-2026-07-01", forHTTPHeaderField: "anthropic-beta")
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else {
            let message = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])
                .flatMap { ($0["error"] as? [String: Any])?["message"] as? String }
                ?? String(data: data, encoding: .utf8) ?? ""
            throw FoodAIError.http(status, message)
        }

        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw FoodAIError.emptyResponse
        }
        if json["stop_reason"] as? String == "refusal" { throw FoodAIError.refused }
        let blocks = json["content"] as? [[String: Any]] ?? []
        guard let text = blocks.first(where: { $0["type"] as? String == "text" })?["text"] as? String,
              let textData = text.data(using: .utf8) else {
            throw FoodAIError.emptyResponse
        }
        do {
            return try JSONDecoder().decode(AIFoodResult.self, from: textData)
        } catch {
            throw FoodAIError.decoding(error.localizedDescription)
        }
    }

    private static let schema: [String: Any] = [
        "type": "object",
        "properties": [
            "dish_name": ["type": "string"],
            "items": [
                "type": "array",
                "items": [
                    "type": "object",
                    "properties": [
                        "name": ["type": "string"],
                        "grams": ["type": "number"],
                        "calories": ["type": "number"],
                        "protein_g": ["type": "number"],
                        "carbs_g": ["type": "number"],
                        "fat_g": ["type": "number"]
                    ],
                    "required": ["name", "grams", "calories", "protein_g", "carbs_g", "fat_g"],
                    "additionalProperties": false
                ]
            ],
            "confidence": ["type": "string", "enum": ["low", "medium", "high"]],
            "notes": ["type": "string"]
        ],
        "required": ["dish_name", "items", "confidence", "notes"],
        "additionalProperties": false
    ]

    /// 缩放到长边 1568 px 以内（超过会被 API 自动缩小，白白浪费上传流量）
    static func prepare(_ image: UIImage) -> Data {
        let maxSide: CGFloat = 1568
        let size = image.size
        let scale = min(1, maxSide / max(size.width, size.height))
        let target = CGSize(width: size.width * scale, height: size.height * scale)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        let resized = UIGraphicsImageRenderer(size: target, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
        return resized.jpegData(compressionQuality: 0.8) ?? Data()
    }
}

extension AIFoodItem {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decode(String.self, forKey: .name)
        grams = try c.decode(Double.self, forKey: .grams)
        calories = try c.decode(Double.self, forKey: .calories)
        protein = try c.decode(Double.self, forKey: .protein)
        carbs = try c.decode(Double.self, forKey: .carbs)
        fat = try c.decode(Double.self, forKey: .fat)
    }
}

extension Double {
    var cleanString: String {
        truncatingRemainder(dividingBy: 1) == 0 ? String(Int(self)) : String(format: "%.1f", self)
    }
}

import Foundation
import UIKit

/// Claude 返回的单个食材（含状态与用量）
struct AIIngredient: Codable {
    var name: String
    var state: String
    var amount: Double
    var unit: String
    var grams: Double
    var kcalPer100: Double
    var proteinPer100: Double
    var carbsPer100: Double
    var fatPer100: Double

    enum CodingKeys: String, CodingKey {
        case name, state, amount, unit, grams
        case kcalPer100 = "kcal_per_100g", proteinPer100 = "protein_per_100g"
        case carbsPer100 = "carbs_per_100g", fatPer100 = "fat_per_100g"
    }
}

struct AIPhotoResult: Codable {
    var dishName: String
    var ingredients: [AIIngredient]
    var confidence: String
    var notes: String

    enum CodingKeys: String, CodingKey {
        case dishName = "dish_name", ingredients, confidence, notes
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
        case .refused: return "模型拒绝了这次请求，请换一张照片。"
        case .emptyResponse: return "模型没有返回结果，请重试。"
        case .decoding(let s): return "无法解析返回结果：\(s)"
        }
    }
}

/// 菜品拍照识别 —— App 中唯一使用 LLM 的功能，可选（未设置 Key 时入口隐藏）。
/// 只有照片会发送到 Anthropic；结果会落到本地食物库的"食材 + 状态 + 用量"，可逐项修改。
struct FoodAIAnalyzer {
    static let apiKeyAccount = "anthropic_api_key"
    static let modelDefaultsKey = "ai_model"

    static var isConfigured: Bool { !(KeychainStore.get(apiKeyAccount) ?? "").isEmpty }

    var apiKey: String? = KeychainStore.get(FoodAIAnalyzer.apiKeyAccount)
    var model: String = UserDefaults.standard.string(forKey: FoodAIAnalyzer.modelDefaultsKey) ?? AIModelOption.opus.rawValue

    private static var systemPrompt: String {
        """
        你是一名注册营养师，擅长中国家常菜的食材拆解与热量估算。
        根据照片把这餐拆成"食材"粒度：每种食材给出名称、状态（生/熟、去皮/带皮、水煮/煎/炒/炸等）、\
        数量与单位（如 鸡蛋 3 颗、鸡胸肉 200 g）、可食部克数，以及该状态下每 100 g 的营养。
        规则：
        - 名称和状态尽量从下列本地食材目录中选择（方括号内为可选状态），目录中没有的再自拟：
          \(FoodDatabase.catalog)
        - 炒菜要把烹调用油单独列为"食用油"（一般每份 8-15 g），糖、淀粉等调料同理。
        - 照片里是熟食时，肉类、米饭等按"熟"的状态与熟重估计。
        - 参考餐具估计份量（标准饭碗约 11-12 cm，盛米饭约 150 g；餐盘约 22-26 cm）。
        - 能按个数计的（鸡蛋、鸡腿、包子）用个数单位，其余用 g（amount 即克数）。
        - 若照片中不是食物，ingredients 返回空数组并在 notes 中说明。
        dish_name 用简短中文概括这餐；notes 用一两句中文说明估算依据或不确定之处。
        """
    }

    func analyze(image: UIImage, hint: String) async throws -> AIPhotoResult {
        guard let apiKey, !apiKey.isEmpty else { throw FoodAIError.missingKey }
        var text = "请把这张照片中的食物拆成食材并估算。"
        if !hint.isEmpty { text += "\n补充说明：\(hint)" }
        let content: [[String: Any]] = [
            ["type": "image", "source": ["type": "base64", "media_type": "image/jpeg",
                                         "data": Self.prepare(image).base64EncodedString()]],
            ["type": "text", "text": text]
        ]
        var body: [String: Any] = [
            "model": model,
            "max_tokens": 16000,
            "system": Self.systemPrompt,
            "messages": [["role": "user", "content": content]],
            "output_config": ["effort": "medium", "format": ["type": "json_schema", "schema": Self.schema]]
        ]
        var request = URLRequest(url: URL(string: "https://api.anthropic.com/v1/messages")!)
        request.httpMethod = "POST"
        request.timeoutInterval = 300
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue("2026-10-21", forHTTPHeaderField: "anthropic-version")
        if model != AIModelOption.haiku.rawValue {
            // 主模型被安全分类器拒绝时，服务端自动换用后备模型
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
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw FoodAIError.emptyResponse }
        if json["stop_reason"] as? String == "refusal" { throw FoodAIError.refused }
        let blocks = json["content"] as? [[String: Any]] ?? []
        guard let out = blocks.first(where: { $0["type"] as? String == "text" })?["text"] as? String,
              let outData = out.data(using: .utf8) else { throw FoodAIError.emptyResponse }
        do { return try JSONDecoder().decode(AIPhotoResult.self, from: outData) }
        catch { throw FoodAIError.decoding(error.localizedDescription) }
    }

    /// AI 结果 → 规则化食材。能匹配本地库的，用本地库该状态的营养数据（保证同一食材前后一致）
    static func toIngredients(_ items: [AIIngredient]) -> [Ingredient] {
        items.map { a in
            if let food = FoodDatabase.bestMatch(for: a.name) {
                let v = FoodDatabase.bestVariant(of: food, state: a.state)
                let unit = food.unit(for: v)
                let useUnit = a.unit == unit && a.amount > 0
                return Ingredient(name: food.name, variant: v.label,
                                  amount: useUnit ? a.amount : a.grams.rounded(), unit: useUnit ? unit : "g",
                                  unitGrams: food.unitGrams(for: v), per100: v.per100, source: .database)
            }
            let isCount = a.unit != "g" && a.unit != "克" && a.amount > 0
            return Ingredient(name: a.name, variant: a.state,
                              amount: isCount ? a.amount : a.grams.rounded(), unit: isCount ? a.unit : "g",
                              unitGrams: isCount ? a.grams / a.amount : 100,
                              per100: Per100(kcal: a.kcalPer100, protein: a.proteinPer100, carbs: a.carbsPer100, fat: a.fatPer100),
                              source: .photoAI)
        }
    }

    private static let schema: [String: Any] = [
        "type": "object",
        "properties": [
            "dish_name": ["type": "string"],
            "ingredients": [
                "type": "array",
                "items": [
                    "type": "object",
                    "properties": [
                        "name": ["type": "string"],
                        "state": ["type": "string"],
                        "amount": ["type": "number"],
                        "unit": ["type": "string"],
                        "grams": ["type": "number"],
                        "kcal_per_100g": ["type": "number"],
                        "protein_per_100g": ["type": "number"],
                        "carbs_per_100g": ["type": "number"],
                        "fat_per_100g": ["type": "number"]
                    ],
                    "required": ["name", "state", "amount", "unit", "grams", "kcal_per_100g",
                                 "protein_per_100g", "carbs_per_100g", "fat_per_100g"],
                    "additionalProperties": false
                ]
            ],
            "confidence": ["type": "string", "enum": ["low", "medium", "high"]],
            "notes": ["type": "string"]
        ],
        "required": ["dish_name", "ingredients", "confidence", "notes"],
        "additionalProperties": false
    ]

    /// 缩放到长边 1568 px 以内（超过会被 API 自动缩小，白白浪费上传流量）
    static func prepare(_ image: UIImage) -> Data {
        let maxSide: CGFloat = 1568
        let scale = min(1, maxSide / max(image.size.width, image.size.height))
        let target = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        let resized = UIGraphicsImageRenderer(size: target, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
        return resized.jpegData(compressionQuality: 0.8) ?? Data()
    }
}

extension Double {
    var cleanString: String {
        truncatingRemainder(dividingBy: 1) == 0 ? String(Int(self)) : String(format: "%.1f", self)
    }
}

import Foundation
import UIKit

/// 模型返回的单个食材（含状态与用量）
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

/// Kimi（Moonshot AI）开放平台：国际版与中国版是两个独立平台，API Key 不通用
enum KimiRegion: String, CaseIterable, Identifiable {
    case global, china
    var id: String { rawValue }
    var title: String { self == .global ? "国际版（platform.kimi.ai）" : "中国版（platform.kimi.com）" }
    var endpoint: URL {
        URL(string: self == .global ? "https://api.moonshot.ai/v1/chat/completions"
                                    : "https://api.moonshot.cn/v1/chat/completions")!
    }
    /// 列出模型的接口，用来验证 Key 属于哪个平台
    var modelsURL: URL {
        URL(string: self == .global ? "https://api.moonshot.ai/v1/models" : "https://api.moonshot.cn/v1/models")!
    }
    var consoleURL: URL {
        URL(string: self == .global ? "https://platform.kimi.ai/console/api-keys"
                                    : "https://platform.kimi.com/console/api-keys")!
    }
}

/// 支持图片输入的 Kimi 模型（官方文档：kimi-k3.1-pro、kimi-k3 支持文本、图片、视频输入）
enum AIModelOption: String, CaseIterable, Identifiable {
    case k31pro = "kimi-k3.1-pro"
    case k3 = "kimi-k3"
    var id: String { rawValue }
    var title: String {
        switch self {
        case .k31pro: return "Kimi K3.1 Pro（推荐）"
        case .k3: return "Kimi K3"
        }
    }
}

enum FoodAIError: LocalizedError {
    case missingKey, http(Int, String), refused, emptyResponse, decoding(String)
    var errorDescription: String? {
        switch self {
        case .missingKey: return "还没有设置 Kimi API Key。请到「我的 → AI 识别设置」中填写。"
        case .http(401, _): return "API Key 无效（HTTP 401）。请确认 Key 正确，并且选择了创建 Key 的那个平台（国际版 / 中国版）。"
        case .http(let code, let msg): return "请求失败（HTTP \(code)）：\(msg)"
        case .refused: return "模型拒绝了这次请求，请换一张照片。"
        case .emptyResponse: return "模型没有返回结果，请重试。"
        case .decoding(let s): return "无法解析返回结果：\(s)"
        }
    }
}

/// 菜品拍照识别 —— App 中唯一使用 LLM 的功能，可选（未设置 Key 时入口隐藏）。
/// 只有照片和补充说明会发送到 Kimi（Moonshot AI）；结果会落到本地食物库的"食材 + 状态 + 用量"，可逐项修改。
struct FoodAIAnalyzer {
    static let apiKeyAccount = "kimi_api_key"
    static let modelDefaultsKey = "ai_model_kimi"
    static let regionDefaultsKey = "ai_kimi_region"

    static var isConfigured: Bool { !(KeychainStore.get(apiKeyAccount) ?? "").isEmpty }

    /// 用 Key 分别请求国际版、中国版的模型列表：哪边返回 200，Key 就属于哪个平台。
    /// 只发送 Key 本身（请求头），不发送任何照片或个人数据。
    static func detectRegion(apiKey: String) async -> KimiRegion? {
        for region in [KimiRegion.global, .china] {
            var request = URLRequest(url: region.modelsURL)
            request.timeoutInterval = 20
            request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
            if let (_, response) = try? await URLSession.shared.data(for: request),
               (response as? HTTPURLResponse)?.statusCode == 200 {
                return region
            }
        }
        return nil
    }

    var apiKey: String? = KeychainStore.get(FoodAIAnalyzer.apiKeyAccount)
    var model: String = UserDefaults.standard.string(forKey: FoodAIAnalyzer.modelDefaultsKey) ?? AIModelOption.k31pro.rawValue
    var region: KimiRegion = KimiRegion(rawValue: UserDefaults.standard.string(forKey: FoodAIAnalyzer.regionDefaultsKey) ?? "") ?? .global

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

        只输出一个 JSON 对象，不要输出其他文字，格式如下（数值都用数字，不要带单位）：
        {"dish_name": "字符串", "confidence": "low|medium|high", "notes": "字符串",
         "ingredients": [{"name": "字符串", "state": "字符串", "amount": 数字, "unit": "字符串",
                          "grams": 数字, "kcal_per_100g": 数字, "protein_per_100g": 数字,
                          "carbs_per_100g": 数字, "fat_per_100g": 数字}]}
        """
    }

    /// 构造请求（OpenAI 兼容的 Chat Completions；JSON 模式 + 提示词中写明字段）
    func makeRequest(image: UIImage, hint: String, apiKey: String) throws -> URLRequest {
        var text = "请把这张照片中的食物拆成食材并估算，按要求输出 JSON。"
        if !hint.isEmpty { text += "\n补充说明：\(hint)" }
        let dataURL = "data:image/jpeg;base64," + Self.prepare(image).base64EncodedString()
        let body: [String: Any] = [
            "model": model,
            "messages": [
                ["role": "system", "content": Self.systemPrompt],
                ["role": "user", "content": [
                    ["type": "image_url", "image_url": ["url": dataURL]],
                    ["type": "text", "text": text]
                ]]
            ],
            "response_format": ["type": "json_object"],
            // K3 系列始终开启思考，只能调强度；识别菜品用 low 即可，更快更省
            "reasoning_effort": "low",
            "max_tokens": 16000
        ]
        var request = URLRequest(url: region.endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = 300
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        return request
    }

    func analyze(image: UIImage, hint: String) async throws -> AIPhotoResult {
        guard let apiKey, !apiKey.isEmpty else { throw FoodAIError.missingKey }
        let request = try makeRequest(image: image, hint: hint, apiKey: apiKey)
        let (data, response) = try await URLSession.shared.data(for: request)
        return try Self.parse(data: data, status: (response as? HTTPURLResponse)?.statusCode ?? 0)
    }

    /// 解析 Chat Completions 响应：取 choices[0].message.content（思考过程在 reasoning_content，不使用）
    static func parse(data: Data, status: Int) throws -> AIPhotoResult {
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
        do { return try JSONDecoder().decode(AIPhotoResult.self, from: Data(text.utf8)) }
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

    /// 缩放到长边 1568 px 以内（足够识别菜品，减少上传流量和图片 token）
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

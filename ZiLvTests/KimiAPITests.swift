import XCTest
import UIKit
@testable import ZiLv

/// Kimi 接口的请求构造与响应解析（不联网）
final class KimiAPITests: XCTestCase {
    private let resultJSON = #"{"dish_name":"番茄炒蛋盖饭","confidence":"medium","notes":"按标准饭碗估计","ingredients":[{"name":"鸡蛋","state":"炒","amount":2,"unit":"颗","grams":100,"kcal_per_100g":190,"protein_per_100g":13,"carbs_per_100g":2,"fat_per_100g":14}]}"#

    private func response(content: String, finish: String = "stop") -> Data {
        let obj: [String: Any] = ["choices": [["index": 0, "finish_reason": finish,
                                               "message": ["role": "assistant", "content": content,
                                                           "reasoning_content": "先识别餐具大小……"]]]]
        return try! JSONSerialization.data(withJSONObject: obj)
    }

    func testParseContentIgnoresReasoning() throws {
        let r = try FoodAIAnalyzer.parse(data: response(content: resultJSON), status: 200)
        XCTAssertEqual(r.dishName, "番茄炒蛋盖饭")
        XCTAssertEqual(r.ingredients.first?.grams, 100)
    }

    func testParseStripsCodeFence() throws {
        let r = try FoodAIAnalyzer.parse(data: response(content: "```json\n\(resultJSON)\n```"), status: 200)
        XCTAssertEqual(r.ingredients.count, 1)
    }

    func testErrors() {
        let err = #"{"error":{"message":"Invalid Authentication","type":"invalid_authentication_error"}}"#
        XCTAssertThrowsError(try FoodAIAnalyzer.parse(data: Data(err.utf8), status: 401)) { e in
            guard case FoodAIError.http(401, let msg) = e else { return XCTFail("\(e)") }
            XCTAssertEqual(msg, "Invalid Authentication")
        }
        XCTAssertThrowsError(try FoodAIAnalyzer.parse(data: response(content: "", finish: "content_filter"), status: 200))
        XCTAssertThrowsError(try FoodAIAnalyzer.parse(data: response(content: "不是 JSON"), status: 200))
    }

    func testRequestShape() throws {
        let img = UIGraphicsImageRenderer(size: CGSize(width: 20, height: 20)).image { c in
            UIColor.red.setFill(); c.fill(CGRect(x: 0, y: 0, width: 20, height: 20))
        }
        var a = FoodAIAnalyzer(apiKey: "sk-test", model: FoodAIAnalyzer.defaultModel, region: .global, provider: .kimi)
        var req = try a.makeRequest(image: img, hint: "少油", apiKey: "sk-test")
        XCTAssertEqual(req.url?.absoluteString, "https://api.moonshot.ai/v1/chat/completions")
        XCTAssertEqual(req.value(forHTTPHeaderField: "Authorization"), "Bearer sk-test")
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: req.httpBody!) as? [String: Any])
        XCTAssertEqual(body["model"] as? String, "kimi-k3.1-pro")
        XCTAssertEqual((body["response_format"] as? [String: Any])?["type"] as? String, "json_object")
        let user = try XCTUnwrap((body["messages"] as? [[String: Any]])?.last?["content"] as? [[String: Any]])
        let url = try XCTUnwrap((user.first?["image_url"] as? [String: Any])?["url"] as? String)
        XCTAssertTrue(url.hasPrefix("data:image/jpeg;base64,"))
        XCTAssertTrue((user.last?["text"] as? String ?? "").contains("少油"))

        a.region = .china
        req = try a.makeRequest(image: img, hint: "", apiKey: "sk-test")
        XCTAssertEqual(req.url?.host, "api.moonshot.cn")
    }
}

/// 思考强度、自定义模型、建议优化发送的数据
final class KimiSettingsTests: XCTestCase {
    private let img = UIGraphicsImageRenderer(size: CGSize(width: 10, height: 10)).image { _ in }

    private func body(_ a: FoodAIAnalyzer) throws -> [String: Any] {
        let req = try a.makeRequest(image: img, hint: "", apiKey: "sk-test")
        return try XCTUnwrap(JSONSerialization.jsonObject(with: req.httpBody!) as? [String: Any])
    }

    func testEffortOnlyForK3() throws {
        var a = FoodAIAnalyzer(apiKey: "sk-test", model: "kimi-k3.1-pro", region: .global, provider: .kimi)
        a.effort = .max
        XCTAssertEqual(try body(a)["reasoning_effort"] as? String, "max")
        a.model = "kimi-k3"
        a.effort = .high
        XCTAssertEqual(try body(a)["reasoning_effort"] as? String, "high")
        // 自定义的非 K3 模型：不发送思考强度
        a.model = "kimi-k2.6"
        XCTAssertNil(try body(a)["reasoning_effort"])
        XCTAssertEqual(try body(a)["model"] as? String, "kimi-k2.6")
    }

    func testJSONContentShared() throws {
        let obj: [String: Any] = ["choices": [["finish_reason": "stop",
                                               "message": ["content": "```json\n{\"suggestions\":[\"多吃蔬菜\"]}\n```"]]]]
        let text = try AIClient.jsonContent(data: JSONSerialization.data(withJSONObject: obj), status: 200)
        XCTAssertEqual(text, #"{"suggestions":["多吃蔬菜"]}"#)
    }

    func testSuggestionContextContainsOnlyAggregates() {
        let profile = UserProfile()
        var s = PeriodStats(interval: DateInterval(start: .now.addingTimeInterval(-6 * 86400), duration: 7 * 86400))
        s.elapsedDays = 7
        s.loggedDays = 5
        s.intake = Nutrition(calories: 10000, protein: 400, carbs: 1200, fat: 350)
        s.foodCalories = ["米饭": 3000, "鸡胸肉": 1500]
        s.mealCalories = [.breakfast: 2000, .lunch: 4000, .dinner: 4000]
        let t = MacroTargets(calories: 2000, protein: 120, carbs: 250, fat: 60)
        let ctx = SuggestionOptimizer.dietContext(s, targets: t, profile: profile, kind: .week,
                                                  findings: DietAnalyzer.findings(s, targets: t),
                                                  rules: ["规则建议A"])
        XCTAssertTrue(ctx.contains("日均摄入：热量 2000 千卡"), ctx)
        XCTAssertTrue(ctx.contains("米饭"), ctx)
        XCTAssertTrue(ctx.contains("规则建议A"), ctx)
        XCTAssertFalse(ctx.contains(profile.name), "不应发送用户名字：\(ctx)")

        var w = s
        w.sessions = 3
        w.trainingDays = 3
        w.exerciseCounts = ["深蹲": 2]
        let tctx = SuggestionOptimizer.trainingContext(w, profile: profile, kind: .week, rules: ["练背"])
        XCTAssertTrue(tctx.contains("深蹲 ×2"), tctx)
        XCTAssertFalse(tctx.contains(profile.name), tctx)
    }
}

final class KimiModelListTests: XCTestCase {
    func testParseModels() throws {
        let json = #"{"object":"list","data":[{"id":"kimi-k3.1-pro","object":"model"},{"id":"kimi-k3","object":"model"}]}"#
        XCTAssertEqual(try AIClient.parseModels(data: Data(json.utf8), status: 200), ["kimi-k3", "kimi-k3.1-pro"])
        XCTAssertThrowsError(try AIClient.parseModels(data: Data(#"{"error":{"message":"bad key"}}"#.utf8), status: 401))
    }
}

final class AIIngredientOilTests: XCTestCase {
    private func ai(_ name: String, _ state: String, _ grams: Double) -> AIIngredient {
        AIIngredient(name: name, state: state, amount: grams, unit: "g", grams: grams,
                     kcalPer100: 100, proteinPer100: 10, carbsPer100: 1, fatPer100: 5)
    }

    /// 油已单独列出时，不再选"（含油）"状态，避免油算两次
    func testOilNotCountedTwice() {
        let withOil = FoodAIAnalyzer.toIngredients([ai("鸡胸肉", "煎", 150), ai("青椒", "清炒", 50), ai("食用油", "", 15)])
        XCTAssertEqual(withOil[0].variant, "水煮/蒸")
        XCTAssertEqual(withOil[1].variant, "水煮")
        // 没有单独列油：保留含油状态
        let noOil = FoodAIAnalyzer.toIngredients([ai("鸡胸肉", "煎", 150)])
        XCTAssertEqual(noOil[0].variant, "煎（含油）")
    }
}

final class ExerciseAIAnalyzerTests: XCTestCase {
    func testParseMapsEnumsAndCleansText() throws {
        let json = #"{"body_part":"legs","equipment":"杠铃","record_type":"weightReps","met":30,"muscles":["quads","臀","glutes","unknown"],"summary":"下肢力量","steps":[" 站稳 ",""],"cautions":["膝盖与脚尖同向"],"mistakes":["塌腰"]}"#
        let r = try ExerciseAIAnalyzer.parse(json)
        XCTAssertEqual(r.bodyPart, .legs)
        XCTAssertEqual(r.equipment, .barbell)          // 中文名也能识别
        XCTAssertEqual(r.met, 20)                      // 超出范围被限制
        XCTAssertEqual(r.muscles, [.quads, .glutes])   // 去重、忽略不认识的
        XCTAssertEqual(r.steps, ["站稳"])
        XCTAssertThrowsError(try ExerciseAIAnalyzer.parse("不是 JSON"))
    }

    func testPromptListsAllowedCodes() {
        let p = ExerciseAIAnalyzer.systemPrompt
        XCTAssertTrue(p.contains("quads=大腿前侧"))
        XCTAssertTrue(p.contains("barbell=杠铃"))
        XCTAssertTrue(ExerciseAIAnalyzer.userMessage(name: "保加利亚分腿蹲", existing: nil).contains("保加利亚分腿蹲"))
    }
}

/// 多服务商：请求格式、响应解析、用量
final class AIProviderTests: XCTestCase {
    private let img = UIGraphicsImageRenderer(size: CGSize(width: 10, height: 10)).image { _ in }

    private func request(_ p: AIProvider, model: String? = nil, base: String? = nil) throws -> (URLRequest, [String: Any]) {
        let a = FoodAIAnalyzer(apiKey: "k", model: model ?? p.defaultModel, region: .china, provider: p, customBaseURL: base)
        let r = try a.makeRequest(image: img, hint: "少油", apiKey: "k")
        return (r, try XCTUnwrap(JSONSerialization.jsonObject(with: r.httpBody!) as? [String: Any]))
    }

    func testEndpointsAndAuth() throws {
        let expected: [AIProvider: String] = [
            .kimi: "https://api.moonshot.cn/v1/chat/completions",
            .qwen: "https://dashscope.aliyuncs.com/compatible-mode/v1/chat/completions",
            .deepseek: "https://api.deepseek.com/v1/chat/completions",
            .zhipu: "https://open.bigmodel.cn/api/paas/v4/chat/completions",
            .doubao: "https://ark.cn-beijing.volces.com/api/v3/chat/completions",
            .openai: "https://api.openai.com/v1/chat/completions",
            .claude: "https://api.anthropic.com/v1/messages"]
        for (p, url) in expected {
            let (r, body) = try request(p)
            XCTAssertEqual(r.url?.absoluteString, url, "\(p)")
            XCTAssertEqual(body["model"] as? String, p.defaultModel)
            if p == .claude {
                XCTAssertEqual(r.value(forHTTPHeaderField: "x-api-key"), "k")
                XCTAssertEqual(r.value(forHTTPHeaderField: "anthropic-version"), AIClient.anthropicVersion)
                XCTAssertNil(r.value(forHTTPHeaderField: "Authorization"))
            } else {
                XCTAssertEqual(r.value(forHTTPHeaderField: "Authorization"), "Bearer k", "\(p)")
            }
        }
    }

    func testClaudeBodyShape() throws {
        let (_, body) = try request(.claude)
        XCTAssertNotNil(body["system"] as? String)
        XCTAssertNotNil(body["max_tokens"] as? Int)
        let msgs = try XCTUnwrap(body["messages"] as? [[String: Any]])
        XCTAssertEqual(msgs.count, 1, "system 不能放在 messages 里")
        let content = try XCTUnwrap(msgs[0]["content"] as? [[String: Any]])
        XCTAssertEqual(content[0]["type"] as? String, "image")
        let src = try XCTUnwrap(content[0]["source"] as? [String: Any])
        XCTAssertEqual(src["type"] as? String, "base64")
        XCTAssertEqual(src["media_type"] as? String, "image/jpeg")
        XCTAssertTrue((content[1]["text"] as? String ?? "").contains("少油"))
        XCTAssertNil(body["response_format"])
        XCTAssertNil(body["reasoning_effort"])
    }

    func testOpenAICompatibleOptions() throws {
        XCTAssertNotNil(try request(.openai).1["max_completion_tokens"])
        XCTAssertNil(try request(.openai).1["max_tokens"])
        XCTAssertNotNil(try request(.deepseek).1["response_format"])
        XCTAssertNil(try request(.zhipu).1["response_format"], "未确认支持 JSON 模式的不发送")
        XCTAssertNil(try request(.qwen).1["reasoning_effort"], "思考强度只发给 Kimi K3")
        XCTAssertNil(try request(.custom, model: "kimi-k3", base: "https://x.com/v1").1["reasoning_effort"])
    }

    func testCustomBaseURL() throws {
        XCTAssertEqual(AIProvider.normalize(" https://a.com/v1/ "), "https://a.com/v1")
        XCTAssertEqual(AIProvider.normalize("https://a.com/v1/chat/completions"), "https://a.com/v1")
        XCTAssertEqual(try request(.custom, model: "m", base: "http://192.168.1.5:11434/v1/").0.url?.absoluteString,
                       "http://192.168.1.5:11434/v1/chat/completions")
        XCTAssertThrowsError(try request(.custom, model: "m", base: "  "))
    }

    func testClaudeResponseParsing() throws {
        let ok = #"{"content":[{"type":"thinking","thinking":"…"},{"type":"text","text":"结果：{\"dish_name\":\"面\",\"confidence\":\"high\",\"notes\":\"\",\"ingredients\":[]}"}],"stop_reason":"end_turn","usage":{"input_tokens":1200,"output_tokens":80}}"#
        let r = try FoodAIAnalyzer.parse(data: Data(ok.utf8), status: 200, format: .anthropic)
        XCTAssertEqual(r.dishName, "面")
        let refusal = #"{"content":[],"stop_reason":"refusal"}"#
        XCTAssertThrowsError(try FoodAIAnalyzer.parse(data: Data(refusal.utf8), status: 200, format: .anthropic)) {
            guard case FoodAIError.refused = $0 else { return XCTFail("\($0)") }
        }
        let err = #"{"type":"error","error":{"type":"authentication_error","message":"invalid x-api-key"}}"#
        XCTAssertThrowsError(try FoodAIAnalyzer.parse(data: Data(err.utf8), status: 401, format: .anthropic)) {
            guard case FoodAIError.http(401, let m) = $0 else { return XCTFail("\($0)") }
            XCTAssertEqual(m, "invalid x-api-key")
        }
        let u = try XCTUnwrap(KimiUsageRecord.parse(Data(ok.utf8), feature: "t", model: "claude-opus-5-5", effort: nil, seconds: 1, provider: .claude))
        XCTAssertEqual(u.promptTokens, 1200)
        XCTAssertEqual(u.completionTokens, 80)
        XCTAssertEqual(u.providerName, "Claude")
    }

    func testModelListFiltersUnusable() throws {
        let json = #"{"data":[{"id":"gpt-4o"},{"id":"text-embedding-3-large"},{"id":"tts-1"},{"id":"whisper-1"},{"id":"gpt-4o-mini"}]}"#
        XCTAssertEqual(try AIClient.parseModels(data: Data(json.utf8), status: 200), ["gpt-4o", "gpt-4o-mini"])
    }

    func testVisionAvailability() {
        XCTAssertFalse(AIProvider.deepseek.supportsVision)
        for p in AIProvider.allCases where p != .deepseek && p != .custom { XCTAssertTrue(p.supportsVision, "\(p)") }
        XCTAssertEqual(Set(AIProvider.allCases.map(\.keyAccount)).count, AIProvider.allCases.count, "每家 Key 分开保存")
        XCTAssertEqual(AIProvider.kimi.keyAccount, "kimi_api_key", "沿用原来的 Kimi Key")
    }
}

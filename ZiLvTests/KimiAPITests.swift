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
        var a = FoodAIAnalyzer(apiKey: "sk-test", model: FoodAIAnalyzer.defaultModel, region: .global)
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
        var a = FoodAIAnalyzer(apiKey: "sk-test", model: "kimi-k3.1-pro", region: .global)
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
        let text = try KimiClient.jsonContent(data: JSONSerialization.data(withJSONObject: obj), status: 200)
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
        XCTAssertEqual(try KimiClient.parseModels(data: Data(json.utf8), status: 200), ["kimi-k3", "kimi-k3.1-pro"])
        XCTAssertThrowsError(try KimiClient.parseModels(data: Data(#"{"error":{"message":"bad key"}}"#.utf8), status: 401))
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

import XCTest
import UIKit
@testable import FitnessAndHealth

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
        var a = FoodAIAnalyzer(apiKey: "sk-test", model: AIModelOption.k31pro.rawValue, region: .global)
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

import XCTest
@testable import FitnessAndHealth

@MainActor
final class HealthSyncTests: XCTestCase {
    func testResultSummary() {
        XCTAssertEqual(HealthAutoSync.Result().summary, "已是最新，没有新数据")
        XCTAssertEqual(HealthAutoSync.Result(weights: 3, workouts: 2).summary, "新增 3 次称重、2 条训练")
        XCTAssertEqual(HealthAutoSync.Result(cycleDays: 5).summary, "新增 5 天经期记录")
    }
}

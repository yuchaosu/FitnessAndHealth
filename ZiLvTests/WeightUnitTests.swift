import XCTest
import SwiftUI
@testable import ZiLv

final class WeightUnitTests: XCTestCase {
    override func tearDown() { UserDefaults.standard.removeObject(forKey: WeightUnit.defaultsKey) }

    func testConversionsAndText() {
        let lb = WeightUnit.lb
        XCTAssertEqual(lb.fromKg(100), 220.462, accuracy: 0.001)
        XCTAssertEqual(lb.toKg(225), 102.058, accuracy: 0.001)
        XCTAssertEqual(lb.text(60), "132.3 lb")
        XCTAssertEqual(WeightUnit.kg.text(62.5), "62.5 kg")
        XCTAssertEqual(WeightUnit.kg.text(60, space: false), "60kg")
        XCTAssertEqual(lb.fineStep, 1)
        XCTAssertEqual(WeightUnit.kg.fineStep, 0.5)
        XCTAssertEqual(lb.coarseStep(kgStep: 2.5), 5)
        XCTAssertEqual(lb.coarseStep(kgStep: 1), 2.5)
        XCTAssertEqual(WeightUnit.kg.coarseStep(kgStep: 2.5), 2.5)
    }

    func testInputRoundTripIsStable() {
        let lb = WeightUnit.lb
        // 输入 135 磅保存成公斤，再显示仍是 135
        for v in [45.0, 135, 225, 315, 2.5] {
            XCTAssertEqual(lb.number(lb.kgFromInput(v)), String(Int(v) == Int(v.rounded()) && v.truncatingRemainder(dividingBy: 1) == 0 ? "\(Int(v))" : "\(v)"))
        }
        var kg = 0.0
        let b = Binding(get: { kg }, set: { kg = $0 }).inWeightUnit(lb)
        b.wrappedValue = 100
        XCTAssertEqual(kg, 45.359, accuracy: 0.001)
        XCTAssertEqual(b.wrappedValue, 100, accuracy: 0.01)
    }

    func testCurrentUnitAffectsSummaries() {
        UserDefaults.standard.set("lb", forKey: WeightUnit.defaultsKey)
        XCTAssertEqual(WatchSetDTO(weight: 100, reps: 5).summary(.weightReps), "220.5lb×5")
        XCTAssertEqual(FitnessGoal.rateLabel(0.5), "1.1 lb")
        XCTAssertEqual(60.0.weightText, "132.3 lb")
        UserDefaults.standard.set("kg", forKey: WeightUnit.defaultsKey)
        XCTAssertEqual(WatchSetDTO(weight: 100, reps: 5).summary(.weightReps), "100kg×5")
    }

    func testPlanPayloadCarriesUnitAndOldPayloadDecodes() throws {
        let p = WatchPlanPayload(planTitle: "t", generatedAt: .now, days: [], previousSets: [:], weightUnit: .lb)
        XCTAssertEqual(WatchCoding.decode(WatchPlanPayload.self, from: WatchCoding.encode(p))?.weightUnit, .lb)
        // 旧版本没有这个字段
        let old = #"{"planTitle":"t","generatedAt":1800000000,"days":[],"previousSets":{}}"#
        let decoded = try XCTUnwrap(WatchCoding.decode(WatchPlanPayload.self, from: Data(old.utf8)))
        XCTAssertNil(decoded.weightUnit)
    }

    func testLiveCommandEditRemainingRoundTrip() {
        let c = WatchLiveCommand.editRemaining(exercise: 1, weight: 61.235, reps: 5)
        XCTAssertEqual(WatchCoding.decode(WatchLiveCommand.self, from: WatchCoding.encode(c)), c)
    }
}

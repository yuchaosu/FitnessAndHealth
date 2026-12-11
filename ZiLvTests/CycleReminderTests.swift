import XCTest
@testable import ZiLv

final class CycleReminderTests: XCTestCase {
    private let cal = Calendar(identifier: .gregorian)
    private func d(_ y: Int, _ m: Int, _ day: Int) -> Date { cal.date(from: DateComponents(year: y, month: m, day: day))! }
    private func add(_ n: Int, _ date: Date) -> Date { cal.date(byAdding: .day, value: n, to: date)! }

    /// 3 次经期，每次 5 天，周期 28 天；最近一次 11 月 2 日开始
    private func predictor(today: Date) -> CyclePredictor {
        var flow: [(date: Date, flow: FlowLevel)] = []
        for start in [d(2026, 9, 7), d(2026, 10, 5), d(2026, 11, 2)] {
            for i in 0..<5 { flow.append((add(i, start), .medium)) }
        }
        return CyclePredictor(flowDays: flow, today: today, calendar: cal)
    }

    func testScheduleMatchesPrediction() throws {
        let today = d(2026, 11, 20)
        let p = predictor(today: today)
        XCTAssertEqual(p.averageCycleLength, 28)
        let next = try XCTUnwrap(p.nextPeriodStart)
        XCTAssertEqual(next, d(2026, 11, 30))
        let all = CycleReminders.plan(p, enabled: Set(CycleReminders.Kind.allCases), hour: 8, now: today, calendar: cal)

        let soon = all.filter { $0.kind == .periodSoon }
        XCTAssertEqual(soon.count, 3)
        XCTAssertEqual(soon[0].date, cal.date(bySettingHour: 8, minute: 0, second: 0, of: d(2026, 11, 28)))
        XCTAssertTrue(soon[0].body.contains("卫生巾"))

        let end = all.filter { $0.kind == .periodEnd }
        XCTAssertEqual(cal.startOfDay(for: end[0].date), d(2026, 12, 4), "5 天经期：开始日 + 4")
        XCTAssertTrue(end[0].body.contains("不用"))

        // 下一个周期（12 月 28 日开始）的排卵日 12 月 14 日：易孕期 12 月 9 日 – 15 日
        let fs = all.filter { $0.kind == .fertileStart }.map { cal.startOfDay(for: $0.date) }
        let fe = all.filter { $0.kind == .fertileEnd }.map { cal.startOfDay(for: $0.date) }
        XCTAssertTrue(fs.contains(d(2026, 12, 9)))
        XCTAssertTrue(fe.contains(d(2026, 12, 15)))
        // 本周期的易孕期（11 月 11–17 日）已过，不再提醒
        XCTAssertFalse(fs.contains(d(2026, 11, 11)))
        XCTAssertTrue(all.allSatisfy { $0.date > today })
        XCTAssertEqual(all, all.sorted { $0.date < $1.date })
        XCTAssertEqual(Set(all.map(\.id)).count, all.count)
    }

    func testEachSwitchIsIndependent() {
        let today = d(2026, 11, 20)
        let p = predictor(today: today)
        for kind in CycleReminders.Kind.allCases {
            let r = CycleReminders.plan(p, enabled: [kind], now: today, calendar: cal)
            XCTAssertFalse(r.isEmpty, "\(kind)")
            XCTAssertTrue(r.allSatisfy { $0.kind == kind }, "\(kind) 开关只影响自己")
        }
        XCTAssertTrue(CycleReminders.plan(p, enabled: [], now: today, calendar: cal).isEmpty)
        XCTAssertTrue(CycleReminders.plan(CyclePredictor(flowDays: [], today: today, calendar: cal),
                                          enabled: Set(CycleReminders.Kind.allCases), now: today, calendar: cal).isEmpty,
                      "没有记录时不提醒")
    }

    func testOngoingPeriodGetsEndReminder() {
        // 11 月 2 日开始，今天 11 月 3 日（经期第 2 天）
        let today = cal.date(bySettingHour: 7, minute: 0, second: 0, of: d(2026, 11, 3))!
        var flow: [(date: Date, flow: FlowLevel)] = []
        for start in [d(2026, 9, 7), d(2026, 10, 5)] { for i in 0..<5 { flow.append((add(i, start), .medium)) } }
        flow.append((d(2026, 11, 2), .heavy)); flow.append((d(2026, 11, 3), .heavy))
        let p = CyclePredictor(flowDays: flow, today: today, calendar: cal)
        XCTAssertTrue(p.isPeriodOngoing)
        let ends = CycleReminders.plan(p, enabled: [.periodEnd], hour: 20, now: today, calendar: cal)
        XCTAssertEqual(ends.first?.date, cal.date(bySettingHour: 20, minute: 0, second: 0, of: d(2026, 11, 6)))
    }

    func testDefaults() {
        XCTAssertTrue(CycleReminders.Kind.periodSoon.defaultOn)
        XCTAssertTrue(CycleReminders.Kind.periodEnd.defaultOn)
        XCTAssertFalse(CycleReminders.Kind.fertileStart.defaultOn)
        XCTAssertFalse(CycleReminders.Kind.fertileEnd.defaultOn)
        XCTAssertEqual(Set(CycleReminders.Kind.allCases.map(\.defaultsKey)).count, 4)
    }
}

final class CycleNudgeTests: XCTestCase {
    private let cal = Calendar(identifier: .gregorian)
    private func d(_ y: Int, _ m: Int, _ day: Int) -> Date { cal.date(from: DateComponents(year: y, month: m, day: day))! }
    private func add(_ n: Int, _ date: Date) -> Date { cal.date(byAdding: .day, value: n, to: date)! }
    private func flows(_ starts: [Date], len: Int = 5) -> [(date: Date, flow: FlowLevel)] {
        starts.flatMap { s in (0..<len).map { (add($0, s), FlowLevel.medium) } }
    }
    private let history = [Date]()

    func testWindowBeforePredictedStart() {
        let starts = [d(2026, 9, 7), d(2026, 10, 5), d(2026, 11, 2)]   // 下次 11 月 30 日
        for (today, expected) in [(d(2026, 11, 27), nil), (d(2026, 11, 28), CycleNudge.State.soon(days: 2, start: d(2026, 11, 30))),
                                  (d(2026, 11, 30), .soon(days: 0, start: d(2026, 11, 30))), (d(2026, 12, 2), .late(days: 2))] {
            let p = CyclePredictor(flowDays: flows(starts), today: today, endedPeriodStart: d(2026, 11, 2), calendar: cal)
            XCTAssertEqual(CycleNudge.state(p, endedPeriodStart: d(2026, 11, 2), today: today, calendar: cal), expected, "\(today)")
        }
    }

    func testOngoingUntilPredictedEndThenHidden() {
        // 12 月 1 日来了（只点了开始，没有逐天记录）
        let f = flows([d(2026, 9, 7), d(2026, 10, 5), d(2026, 11, 2)]) + [(d(2026, 12, 1), FlowLevel.medium)]
        let day3 = d(2026, 12, 3)
        let p = CyclePredictor(flowDays: f, today: day3, calendar: cal)
        XCTAssertEqual(CycleNudge.state(p, endedPeriodStart: nil, today: day3, calendar: cal),
                       .ongoing(day: 3, start: d(2026, 12, 1), predictedEnd: d(2026, 12, 5)))
        // 预测最后一天后 2 天仍可点结束，之后不再显示
        let late = d(2026, 12, 8)
        XCTAssertNil(CycleNudge.state(CyclePredictor(flowDays: f, today: late, calendar: cal), endedPeriodStart: nil, today: late, calendar: cal))
        // 点了结束就不显示
        XCTAssertNil(CycleNudge.state(p, endedPeriodStart: d(2026, 12, 1), today: day3, calendar: cal))
    }
}

import Foundation
import SwiftData
import UserNotifications

/// 经期与易孕期提醒：根据预测在本机排定本地通知（不联网）。四种提醒各有独立开关。
enum CycleReminders {
    enum Kind: String, CaseIterable, Identifiable {
        case periodSoon, periodEnd, fertileStart, fertileEnd
        var id: String { rawValue }

        var toggleTitle: String {
            switch self {
            case .periodSoon: return "经期前两天提醒带用品"
            case .periodEnd: return "经期结束日提醒"
            case .fertileStart: return "易孕期开始提醒"
            case .fertileEnd: return "易孕期结束提醒"
            }
        }

        var defaultsKey: String { "cycle_reminder_\(rawValue)" }
        /// 经期两项默认开启，易孕期两项默认关闭
        var defaultOn: Bool { self == .periodSoon || self == .periodEnd }

        var isOn: Bool {
            UserDefaults.standard.object(forKey: defaultsKey) as? Bool ?? defaultOn
        }
    }

    struct Reminder: Equatable {
        var kind: Kind
        var date: Date
        var title: String
        var body: String
        var id: String { "cycle-\(kind.rawValue)-\(Int(date.timeIntervalSince1970))" }
    }

    static let hourKey = "cycle_reminder_hour"
    static let minuteKey = "cycle_reminder_minute"
    static let idPrefix = "cycle-"
    /// 往后排几个周期
    static let cyclesAhead = 3

    static var hour: Int { UserDefaults.standard.object(forKey: hourKey) as? Int ?? 8 }
    static var minute: Int { UserDefaults.standard.integer(forKey: minuteKey) }

    /// 根据预测计算之后要发的提醒（纯函数，便于测试）
    static func plan(_ p: CyclePredictor, enabled: Set<Kind>, hour: Int = 8, minute: Int = 0,
                     now: Date = .now, calendar: Calendar = .current) -> [Reminder] {
        guard p.hasHistory, !enabled.isEmpty else { return [] }
        func at(_ day: Date) -> Date {
            calendar.date(bySettingHour: hour, minute: minute, second: 0, of: calendar.startOfDay(for: day)) ?? day
        }
        func add(_ d: Int, _ day: Date) -> Date { calendar.date(byAdding: .day, value: d, to: day) ?? day }
        let md = Date.FormatStyle().month(.defaultDigits).day()
        let periodLen = max(1, p.averagePeriodLength)
        var out: [Reminder] = []

        // 当前经期还在进行：预测的结束日
        if p.isPeriodOngoing, let last = p.lastPeriod {
            let end = add(periodLen - 1, last.start)
            if enabled.contains(.periodEnd) {
                out.append(Reminder(kind: .periodEnd, date: at(end), title: "经期预计今天结束",
                                    body: "从明天起可以不用随身带卫生巾、棉条了。"))
            }
        }

        let starts = p.predictedStarts(count: cyclesAhead)
        for start in starts {
            let end = add(periodLen - 1, start)
            if enabled.contains(.periodSoon) {
                out.append(Reminder(kind: .periodSoon, date: at(add(-2, start)), title: "经期预计两天后开始",
                                    body: "预计 \(start.formatted(md)) 开始，记得随身带卫生巾、棉条等用品。"))
            }
            if enabled.contains(.periodEnd) {
                out.append(Reminder(kind: .periodEnd, date: at(end), title: "经期预计今天结束",
                                    body: "从明天起可以不用随身带卫生巾、棉条了。"))
            }
        }

        // 易孕期：每个周期的排卵日 = 下次月经 − 14 天，易孕期为排卵日前 5 天至后 1 天
        let nextStarts = starts + (starts.last.map { [add(p.averageCycleLength, $0)] } ?? [])
        for next in nextStarts {
            let ovulation = add(-CyclePredictor.lutealLength, next)
            let fStart = add(-5, ovulation), fEnd = add(1, ovulation)
            if enabled.contains(.fertileStart) {
                out.append(Reminder(kind: .fertileStart, date: at(fStart), title: "今天进入易孕期",
                                    body: "预计持续到 \(fEnd.formatted(md))。"))
            }
            if enabled.contains(.fertileEnd) {
                out.append(Reminder(kind: .fertileEnd, date: at(fEnd), title: "易孕期今天结束",
                                    body: "按预测，明天起离开易孕期。"))
            }
        }

        var seen = Set<String>()
        return out.filter { $0.date > now && seen.insert($0.id).inserted }.sorted { $0.date < $1.date }
    }

    static var enabledKinds: Set<Kind> { Set(Kind.allCases.filter(\.isOn)) }

    /// 重新排定所有经期提醒（记录变化、开关变化、App 回到前台时调用）
    @MainActor
    static func reschedule(_ context: ModelContext) async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(idPrefix) }
        center.removePendingNotificationRequests(withIdentifiers: pending)
        let enabled = enabledKinds
        guard !enabled.isEmpty, CycleSettings.isEnabled,
              (try? context.fetch(FetchDescriptor<UserProfile>()))?.first?.sex == .female else { return }
        let days = CycleStore.allDays(context)
        guard !days.isEmpty else { return }
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else { return }
        let reminders = plan(CyclePredictor(records: days), enabled: enabled, hour: hour, minute: minute)
        for r in reminders {
            let content = UNMutableNotificationContent()
            content.title = r.title
            content.body = r.body
            content.sound = .default
            let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: r.date)
            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
            try? await center.add(UNNotificationRequest(identifier: r.id, content: content, trigger: trigger))
        }
    }

    /// 打开任一提醒时请求通知权限
    static func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }
}

import WidgetKit
import SwiftUI

@main
struct ZiLvWatchWidgets: WidgetBundle {
    var body: some Widget { TodayComplication() }
}

private let brand = Color(red: 0.66, green: 0.56, blue: 1.0)

struct TodayEntry: TimelineEntry {
    var date: Date
    var snapshot: TodaySnapshot?
}

struct TodayProvider: TimelineProvider {
    func placeholder(in context: Context) -> TodayEntry {
        TodayEntry(date: .now, snapshot: TodaySnapshot(date: .now, remainingKcal: 650, budgetKcal: 2000, intakeKcal: 1350,
                                                       proteinG: 90, proteinTargetG: 130, workoutTitle: "上肢推"))
    }
    func getSnapshot(in context: Context, completion: @escaping (TodayEntry) -> Void) {
        completion(TodayEntry(date: .now, snapshot: TodaySnapshot.load() ?? placeholder(in: context).snapshot))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<TodayEntry>) -> Void) {
        let s = TodaySnapshot.load()
        // 过了午夜旧数据作废；之后由手表 App 收到新数据时刷新
        let midnight = Calendar.current.startOfDay(for: .now.addingTimeInterval(86400))
        completion(Timeline(entries: [TodayEntry(date: .now, snapshot: s?.isToday == true ? s : nil)], policy: .after(midnight)))
    }
}

/// 表盘：今天还可以吃多少、今天的训练
struct TodayComplication: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "today", provider: TodayProvider()) { e in
            TodayComplicationView(entry: e).containerBackground(.clear, for: .widget)
        }
        .configurationDisplayName("紫律 · 今天")
        .description("还可以吃多少、今天的训练")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline, .accessoryCorner])
    }
}

struct TodayComplicationView: View {
    let entry: TodayEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        let s = entry.snapshot
        switch family {
        case .accessoryCircular:
            Gauge(value: s?.fraction ?? 0) {
                Image(systemName: "fork.knife")
            } currentValueLabel: {
                Text(s.map { "\(Int($0.remainingKcal))" } ?? "--").font(.system(.body, design: .rounded).bold())
            }
            .gaugeStyle(.accessoryCircular)
            .tint(brand)
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                Text("紫律").font(.caption2).foregroundStyle(brand)
                Text(s.map { "还可以吃 \(Int($0.remainingKcal)) 千卡" } ?? "打开 iPhone 上的紫律").font(.headline).lineLimit(1)
                if let s {
                    Text("蛋白 \(Int(s.proteinG))/\(Int(s.proteinTargetG)) g" + (s.workoutTitle.map { " · \($0)" } ?? " · 休息日"))
                        .font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                }
            }
        case .accessoryCorner:
            Image(systemName: "fork.knife").widgetLabel { Text(s.map { "\(Int($0.remainingKcal)) 千卡" } ?? "--") }
        default:
            Text(s.map { "还可吃 \(Int($0.remainingKcal)) 千卡" } ?? "紫律")
        }
    }
}

import SwiftUI
import SwiftData

/// 可复用的阶段小标签：显示某天所处的周期阶段（可放在首页或日历的单日视图中）。
/// 没有任何经期记录时不显示内容。
struct CyclePhaseBadge: View {
    var date: Date = .now
    /// 紧凑模式只显示阶段名
    var compact = false

    @Query(sort: \PeriodDay.date) private var records: [PeriodDay]
    @AppStorage(CycleSettings.defaultCycleKey) private var defaultCycle = 28
    @AppStorage(CycleSettings.endedPeriodKey) private var endedPeriodStamp: Double = 0

    init(date: Date = .now, compact: Bool = false) {
        self.date = date
        self.compact = compact
    }

    var body: some View {
        let predictor = CyclePredictor(records: records)
        if let info = predictor.info(on: date) {
            CyclePhaseLabel(info: info, compact: compact,
                            daysLate: Calendar.current.isDateInToday(date) ? predictor.daysLate : 0)
        }
    }
}

/// 阶段标签的纯展示部分（不依赖 SwiftData，便于自行传入 `CycleDayInfo`）
struct CyclePhaseLabel: View {
    var info: CycleDayInfo
    var compact = false
    var daysLate = 0

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: info.isOvulationDay ? "sparkle" : info.phase.symbol)
            Text(title).fontWeight(.semibold)
            if !compact {
                Text("· 第 \(info.cycleDay) 天")
                if daysLate > 0 {
                    Text("· 推迟 \(daysLate) 天")
                } else if info.phase != .menstrual || info.isPredicted {
                    Text("· \(info.daysUntilNextPeriod) 天后月经")
                }
            }
        }
        .font(.caption)
        .lineLimit(1)
        .foregroundStyle(info.isOvulationDay ? Color.cycleOvulation : info.phase.color)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background((info.isOvulationDay ? Color.cycleOvulation : info.phase.color).opacity(0.14), in: Capsule())
        .accessibilityElement(children: .combine)
    }

    private var title: String {
        (info.isPredicted && info.phase == .menstrual ? "预测" : "") + (info.isOvulationDay ? "排卵日" : info.phase.title)
    }
}

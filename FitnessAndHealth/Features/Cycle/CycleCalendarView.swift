import SwiftUI

/// 带阶段颜色的月历。实心红色 = 已记录经期；虚线红圈 = 预测经期；青色 = 易孕期；蓝圈 = 排卵日；紫色 = 黄体期。
struct CycleMonthCalendar: View {
    var predictor: CyclePredictor
    var records: [PeriodDay]
    @Binding var month: Date
    var onSelect: (Date) -> Void

    private let cal = Calendar.current
    private static let weekdaySymbols = ["日", "一", "二", "三", "四", "五", "六"]

    var body: some View {
        VStack(spacing: 10) {
            header
            weekdayRow
            grid
            CycleLegend()
        }
    }

    private var header: some View {
        HStack {
            Button { shift(-1) } label: { Image(systemName: "chevron.left") }
                .accessibilityLabel("上个月")
            Spacer()
            Text(month, format: .dateTime.year().month(.wide))
                .font(.headline)
                .environment(\.locale, Locale(identifier: "zh_CN"))
            if !cal.isDate(month, equalTo: .now, toGranularity: .month) {
                Button("本月") { month = .now }.font(.footnote)
            }
            Spacer()
            Button { shift(1) } label: { Image(systemName: "chevron.right") }
                .accessibilityLabel("下个月")
        }
    }

    private var weekdayRow: some View {
        HStack(spacing: 0) {
            ForEach(0..<7, id: \.self) { i in
                Text(Self.weekdaySymbols[(cal.firstWeekday - 1 + i) % 7])
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private var grid: some View {
        let days = monthDays()
        let byDay = Dictionary(records.map { ($0.date.startOfDay, $0) }, uniquingKeysWith: { a, _ in a })
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 6) {
            ForEach(Array(days.enumerated()), id: \.offset) { _, day in
                if let day {
                    let isFuture = day > Date.now.startOfDay
                    Button {
                        onSelect(day)
                    } label: {
                        CycleDayCell(date: day, info: predictor.info(on: day), record: byDay[day])
                    }
                    .buttonStyle(.plain)
                    .disabled(isFuture)
                } else {
                    Color.clear.frame(height: 40)
                }
            }
        }
    }

    private func shift(_ n: Int) {
        month = cal.date(byAdding: .month, value: n, to: month) ?? month
    }

    /// 当月所有日期，前面用 nil 补齐到周起始日
    private func monthDays() -> [Date?] {
        guard let interval = cal.dateInterval(of: .month, for: month) else { return [] }
        let first = interval.start
        let lead = (cal.component(.weekday, from: first) - cal.firstWeekday + 7) % 7
        let count = cal.range(of: .day, in: .month, for: first)?.count ?? 30
        return Array(repeating: nil, count: lead) + (0..<count).map { first.adding(days: $0) }
    }
}

/// 日历中的单日格子
struct CycleDayCell: View {
    var date: Date
    var info: CycleDayInfo?
    var record: PeriodDay?

    private var isToday: Bool { Calendar.current.isDateInToday(date) }

    var body: some View {
        VStack(spacing: 2) {
            ZStack {
                background
                Text("\(Calendar.current.component(.day, from: date))")
                    .font(.system(size: 15, weight: isToday ? .bold : .regular).monospacedDigit())
                    .foregroundStyle(textColor)
            }
            .frame(width: 34, height: 34)
            .overlay(alignment: .topTrailing) {
                if info?.isOvulationDay == true {
                    Image(systemName: "sparkle")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(Color.cycleOvulation)
                        .offset(x: 3, y: -2)
                }
            }
            indicator.frame(height: 5)
        }
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    @ViewBuilder private var background: some View {
        if let record, record.flow.isPeriod {
            Circle().fill(Color.cycleMenstrual)
        } else if let info {
            let strength = info.isPredicted ? 0.75 : 1.0
            switch info.phase {
            case .menstrual:
                if info.isPredicted {
                    Circle().strokeBorder(Color.cycleMenstrual, style: StrokeStyle(lineWidth: 1.5, dash: [3, 2.5]))
                } else {
                    Circle().fill(Color.cycleMenstrual.opacity(0.25))
                }
            case .fertile:
                ZStack {
                    Circle().fill(Color.cycleFertile.opacity(0.22 * strength))
                    if info.isOvulationDay {
                        Circle().strokeBorder(Color.cycleOvulation,
                                              style: StrokeStyle(lineWidth: 2, dash: info.isPredicted ? [3, 2] : []))
                    }
                }
            case .luteal:
                Circle().fill(Color.cycleLuteal.opacity(0.2 * strength))
            case .follicular:
                Circle().fill(Color.cycleFollicular.opacity(0.12 * strength))
            }
        } else {
            Color.clear
        }
        if isToday {
            Circle().strokeBorder(Color.primary.opacity(0.7), lineWidth: 1)
                .padding(-3)
        }
    }

    private var textColor: Color {
        if let record, record.flow.isPeriod { return .white }
        guard let info else { return .primary }
        switch info.phase {
        case .menstrual: return .cycleMenstrual
        case .fertile: return info.isOvulationDay ? .cycleOvulation : .primary
        default: return info.isPredicted ? .primary.opacity(0.75) : .primary
        }
    }

    /// 下方小点：点滴出血（粉）、有症状或备注（灰）
    @ViewBuilder private var indicator: some View {
        HStack(spacing: 2) {
            if record?.flow == .spotting {
                Circle().fill(Color.cycleMenstrual.opacity(0.7)).frame(width: 5, height: 5)
            }
            if let record, !record.symptoms.isEmpty || !record.note.isEmpty {
                Circle().fill(Color.secondary).frame(width: 4, height: 4)
            }
        }
    }

    private var accessibilityText: String {
        var parts = [date.formatted(.dateTime.month().day())]
        if let info {
            parts.append((info.isPredicted ? "预测" : "") + info.phase.title)
            if info.isOvulationDay { parts.append("排卵日") }
        }
        if let record, record.flow != .none { parts.append("经量\(record.flow.title)") }
        return parts.joined(separator: "，")
    }
}

/// 颜色图例
struct CycleLegend: View {
    var body: some View {
        HStack(spacing: 10) {
            item(Circle().fill(Color.cycleMenstrual), "经期")
            item(Circle().strokeBorder(Color.cycleMenstrual, style: StrokeStyle(lineWidth: 1.2, dash: [2, 1.5])), "预测")
            item(Circle().fill(Color.cycleFertile.opacity(0.35)), "易孕")
            item(Circle().strokeBorder(Color.cycleOvulation, lineWidth: 1.5), "排卵")
            item(Circle().fill(Color.cycleLuteal.opacity(0.3)), "黄体")
        }
        .font(.caption2)
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity)
    }

    private func item(_ shape: some View, _ title: String) -> some View {
        HStack(spacing: 3) {
            shape.frame(width: 10, height: 10)
            Text(title)
        }
    }
}

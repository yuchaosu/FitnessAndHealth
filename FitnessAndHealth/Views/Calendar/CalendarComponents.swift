import SwiftUI

extension Color {
    static let exerciseRing = Color(red: 0.98, green: 0.24, blue: 0.40)
    static let overflow = Color(red: 0.92, green: 0.25, blue: 0.20)
}

/// 饼图进度：超过 100% 时，超出部分以橙色从 12 点方向重新叠加，并标出百分比
struct OverflowPie: View {
    var progress: Double
    var color: Color = .mint1
    var showLabel = true
    var label: String? = nil

    var body: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            ZStack {
                Circle().fill(color.opacity(0.15))
                PieSlice(fraction: min(progress, 1)).fill(color)
                if progress > 1 {
                    PieSlice(fraction: min(progress - 1, 1))
                        .fill(Color.overflow.gradient)
                        .shadow(color: .black.opacity(0.25), radius: 2)
                }
                if showLabel {
                    VStack(spacing: 0) {
                        Text(Comparator.pct(progress))
                            .font(.system(size: size * 0.2, weight: .bold).monospacedDigit())
                        if let label {
                            Text(label).font(.system(size: size * 0.12))
                        }
                    }
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.35), radius: 1.5)
                }
            }
            .frame(width: size, height: size)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(1, contentMode: .fit)
    }
}

struct PieSlice: Shape {
    var fraction: Double
    func path(in rect: CGRect) -> Path {
        var p = Path()
        guard fraction > 0 else { return p }
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let r = min(rect.width, rect.height) / 2
        if fraction >= 0.9999 { p.addEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)); return p }
        p.move(to: c)
        p.addArc(center: c, radius: r, startAngle: .degrees(-90),
                 endAngle: .degrees(-90 + 360 * fraction), clockwise: false)
        p.closeSubpath()
        return p
    }
}

/// 圆环进度：超过 100% 时继续绕第二圈（与"健身"App 的圆环一致）
struct OverflowRing: View {
    var progress: Double
    var color: Color
    var lineWidth: CGFloat

    var body: some View {
        ZStack {
            Circle().stroke(color.opacity(0.18), lineWidth: lineWidth)
            Circle().trim(from: 0, to: min(progress, 1))
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
            if progress > 1 {
                Circle().trim(from: 0, to: min(progress - 1, 1))
                    .stroke(color.mix(with: .black, by: 0.25), style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .shadow(color: .black.opacity(0.3), radius: 1)
            }
        }
        .padding(lineWidth / 2)
    }
}

/// 日历中的一天：外圈 = 运动消耗 / 运动目标，内部饼图 = 饮食摄入 / 饮食目标
struct DayRingCell: View {
    var exercise: Double
    var diet: Double
    var lineWidth: CGFloat = 4

    var body: some View {
        ZStack {
            OverflowRing(progress: exercise, color: .exerciseRing, lineWidth: lineWidth)
            OverflowPie(progress: diet, color: dietColor(diet), showLabel: false)
                .padding(lineWidth * 1.9)
        }
        .aspectRatio(1, contentMode: .fit)
    }
}

func dietColor(_ progress: Double) -> Color {
    switch progress {
    case 0: return .mint1
    case ..<0.9: return Color(red: 0.35, green: 0.62, blue: 0.95)
    default: return .mint1
    }
}

struct RingLegend: View {
    var body: some View {
        HStack(spacing: 14) {
            Label { Text("外圈：运动消耗") } icon: { Circle().stroke(Color.exerciseRing, lineWidth: 3).frame(width: 10) }
            Label { Text("饼图：饮食摄入") } icon: { Circle().fill(Color.mint1).frame(width: 10) }
            Label { Text("超出") } icon: { Circle().fill(Color.overflow).frame(width: 10) }
        }
        .font(.caption2)
        .foregroundStyle(.secondary)
    }
}

struct CompareTable: View {
    var rows: [CompareRow]
    var currentLabel: String
    var previousLabel: String

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Text("").frame(maxWidth: .infinity, alignment: .leading)
                Text(currentLabel).frame(width: 92, alignment: .trailing)
                Text(previousLabel).frame(width: 92, alignment: .trailing)
                Text("").frame(width: 18)
            }
            .font(.caption).foregroundStyle(.secondary)
            ForEach(rows) { r in
                HStack {
                    Text(r.title).frame(maxWidth: .infinity, alignment: .leading)
                    Text(r.current).frame(width: 92, alignment: .trailing).monospacedDigit()
                    Text(r.previous).frame(width: 92, alignment: .trailing).monospacedDigit().foregroundStyle(.secondary)
                    Image(systemName: r.better == nil ? "equal" : (r.better! ? "arrow.up.circle.fill" : "arrow.down.circle.fill"))
                        .foregroundStyle(r.better == nil ? Color.secondary : (r.better! ? Color.mint1 : Color.orange))
                        .frame(width: 18)
                }
                .font(.subheadline)
            }
        }
    }
}

struct FindingRow: View {
    let finding: Finding
    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: icon).foregroundStyle(color)
            VStack(alignment: .leading, spacing: 2) {
                Text(finding.title).font(.subheadline.weight(.medium))
                Text(finding.detail).font(.caption).foregroundStyle(.secondary)
            }
        }
    }
    private var icon: String {
        switch finding.level {
        case .over: return "arrow.up.circle.fill"
        case .under: return "arrow.down.circle.fill"
        case .ok: return "checkmark.circle.fill"
        case .info: return "info.circle.fill"
        }
    }
    private var color: Color {
        switch finding.level {
        case .over: return .orange
        case .under: return Color(red: 0.35, green: 0.62, blue: 0.95)
        case .ok: return .mint1
        case .info: return .secondary
        }
    }
}

struct SuggestionList: View {
    var title: String
    var items: [String]
    var body: some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Label(title, systemImage: "lightbulb").font(.subheadline.bold()).foregroundStyle(Color.mint1)
                ForEach(items, id: \.self) { s in
                    HStack(alignment: .top, spacing: 6) {
                        Text("•")
                        Text(s).fixedSize(horizontal: false, vertical: true)
                    }
                    .font(.subheadline)
                }
            }
        }
    }
}

struct SectionTitle: View {
    var title: String
    var symbol: String
    var color: Color
    var body: some View {
        Label(title, systemImage: symbol).font(.title3.bold()).foregroundStyle(color)
    }
}

#if DEBUG
#Preview("饼图 / 圆环") {
    HStack {
        OverflowPie(progress: 0.7, color: .proteinColor, label: "蛋白质")
        OverflowPie(progress: 1.35, color: .fatColor, label: "脂肪")
        DayRingCell(exercise: 1.3, diet: 1.15, lineWidth: 8)
    }
    .padding()
}
#endif

import SwiftUI

/// 选择日历圆环配色：每套配色给出"达标 / 偏少 / 超出"三种状态的预览
struct RingPaletteView: View {
    @AppStorage(RingPalette.storageKey) private var selected = RingPalette.ocean.rawValue

    var body: some View {
        List {
            Section {
                ForEach(RingPalette.allCases) { p in
                    Button { selected = p.rawValue } label: {
                        HStack(spacing: 12) {
                            HStack(spacing: 6) {
                                preview(p, exercise: 0.85, diet: 1.0)
                                preview(p, exercise: 0.45, diet: 0.6)
                                preview(p, exercise: 1.2, diet: 1.3)
                            }
                            Text(p.title).font(.headline).foregroundStyle(.primary)
                            Spacer()
                            if selected == p.rawValue {
                                Image(systemName: "checkmark").font(.headline).foregroundStyle(Color.mint1)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            } footer: {
                Text("预览：达标 / 偏少 / 超出")
            }
        }
        .navigationTitle("日历圆环配色")
        .navigationBarTitleDisplayMode(.inline)
    }

    /// 用指定配色画一个小圆环（不读全局配色，便于并排对比）
    private func preview(_ p: RingPalette, exercise: Double, diet: Double) -> some View {
        Canvas { ctx, size in
            let lw = size.width * 0.13
            let r = size.width / 2 - lw / 2
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            ctx.stroke(Path(ellipseIn: CGRect(origin: .zero, size: size).insetBy(dx: lw / 2, dy: lw / 2)),
                       with: .color(p.exercise.opacity(0.18)), lineWidth: lw)
            var arc = Path()
            arc.addArc(center: c, radius: r, startAngle: .degrees(-90), endAngle: .degrees(-90 + 360 * min(exercise, 1)), clockwise: false)
            ctx.stroke(arc, with: .color(p.exercise), style: StrokeStyle(lineWidth: lw, lineCap: .round))
            if exercise > 1 {
                var arc2 = Path()
                arc2.addArc(center: c, radius: r, startAngle: .degrees(-90), endAngle: .degrees(-90 + 360 * min(exercise - 1, 1)), clockwise: false)
                ctx.stroke(arc2, with: .color(p.exercise.mix(with: .black, by: 0.25)), style: StrokeStyle(lineWidth: lw, lineCap: .round))
            }
            let inner = r - lw
            func sector(_ f: Double) -> Path {
                var s = Path()
                s.move(to: c)
                s.addArc(center: c, radius: inner, startAngle: .degrees(-90), endAngle: .degrees(-90 + 360 * f), clockwise: false)
                s.closeSubpath()
                return s
            }
            ctx.fill(sector(min(diet, 1)), with: .color(diet < 0.9 ? p.dietLow : p.diet))
            if diet > 1 { ctx.fill(sector(min(diet - 1, 1)), with: .color(p.overflow)) }
        }
        .frame(width: 30, height: 30)
    }
}

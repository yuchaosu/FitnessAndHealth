import SwiftUI

/// 正面 + 背面人体肌群图。练到的肌群按强度着色。
struct BodyMapView: View {
    /// 肌群 → 训练量（可大于 1，表示多次/多个动作）
    var muscles: [Muscle: Double]
    var color: Color = .exerciseRing

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 24) {
                figure(front: true)
                figure(front: false)
            }
            .frame(height: 230)
            .frame(maxWidth: .infinity)
            if muscles.isEmpty {
                Text("没有练到的肌群").font(.caption).foregroundStyle(.secondary)
            } else {
                let sorted = muscles.sorted { $0.value > $1.value }
                Text(sorted.map(\.key.title).joined(separator: " · "))
                    .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
        }
    }

    private func figure(front: Bool) -> some View {
        VStack(spacing: 4) {
            Canvas { ctx, size in
                let sx = size.width / 100, sy = size.height / 190
                func r(_ x: Double, _ y: Double, _ w: Double, _ h: Double) -> CGRect {
                    CGRect(x: x * sx, y: y * sy, width: w * sx, height: h * sy)
                }
                let base = Color(.systemGray5)
                let outline = Color(.systemGray3)
                for region in (front ? Self.frontRegions : Self.backRegions) {
                    let rect = r(region.x, region.y, region.w, region.h)
                    let path: Path
                    switch region.shape {
                    case .ellipse: path = Path(ellipseIn: rect)
                    case .rounded(let radius): path = Path(roundedRect: rect, cornerRadius: radius * sx)
                    }
                    var fill = base
                    if let m = region.muscle, let v = muscles[m], v > 0 {
                        fill = color.opacity(0.35 + 0.65 * min(v, 2) / 2)
                    }
                    ctx.fill(path, with: .color(fill))
                    ctx.stroke(path, with: .color(outline), lineWidth: 0.6)
                }
            }
            .aspectRatio(100 / 190, contentMode: .fit)
            Text(front ? "正面" : "背面").font(.caption2).foregroundStyle(.secondary)
        }
    }

    private enum RegionShape { case ellipse, rounded(Double) }
    private struct Region {
        var muscle: Muscle?
        var x: Double, y: Double, w: Double, h: Double
        var shape: RegionShape
        init(_ m: Muscle?, _ x: Double, _ y: Double, _ w: Double, _ h: Double, _ s: RegionShape = .ellipse) {
            muscle = m; self.x = x; self.y = y; self.w = w; self.h = h; shape = s
        }
    }

    // 坐标系：宽 100、高 190
    private static let shared: [Region] = [
        Region(nil, 41, 2, 18, 20),                         // 头
        Region(nil, 45, 20, 10, 8, .rounded(3)),            // 颈
        Region(nil, 37, 79, 26, 14, .rounded(6)),           // 骨盆
        Region(nil, 35, 128, 12, 8),                        // 膝
        Region(nil, 53, 128, 12, 8),
        Region(nil, 35, 176, 12, 7, .rounded(3)),           // 脚
        Region(nil, 53, 176, 12, 7, .rounded(3)),
        Region(nil, 15, 95, 8, 8),                          // 手
        Region(nil, 77, 95, 8, 8),
        Region(.forearms, 16, 68, 9, 28, .rounded(4.5)),
        Region(.forearms, 75, 68, 9, 28, .rounded(4.5)),
        Region(.shoulders, 22, 27, 15, 15),
        Region(.shoulders, 63, 27, 15, 15)
    ]

    private static let frontRegions: [Region] = shared + [
        Region(.traps, 38, 25, 9, 6),
        Region(.traps, 53, 25, 9, 6),
        Region(.chest, 35, 32, 15, 15, .rounded(6)),
        Region(.chest, 50, 32, 15, 15, .rounded(6)),
        Region(.biceps, 19, 42, 10, 25, .rounded(5)),
        Region(.biceps, 71, 42, 10, 25, .rounded(5)),
        Region(.abs, 43, 48, 14, 31, .rounded(4)),
        Region(.obliques, 36, 50, 7, 27, .rounded(3.5)),
        Region(.obliques, 57, 50, 7, 27, .rounded(3.5)),
        Region(.quads, 35, 92, 13, 37, .rounded(6.5)),
        Region(.quads, 52, 92, 13, 37, .rounded(6.5)),
        Region(.calves, 36, 137, 10, 38, .rounded(5)),
        Region(.calves, 54, 137, 10, 38, .rounded(5))
    ]

    private static let backRegions: [Region] = shared + [
        Region(.traps, 37, 24, 26, 18, .rounded(8)),
        Region(.triceps, 19, 42, 10, 25, .rounded(5)),
        Region(.triceps, 71, 42, 10, 25, .rounded(5)),
        Region(.lats, 34, 40, 15, 28, .rounded(7)),
        Region(.lats, 51, 40, 15, 28, .rounded(7)),
        Region(.lowerBack, 42, 66, 16, 14, .rounded(4)),
        Region(.glutes, 36, 80, 14, 17),
        Region(.glutes, 50, 80, 14, 17),
        Region(.hamstrings, 35, 96, 13, 33, .rounded(6.5)),
        Region(.hamstrings, 52, 96, 13, 33, .rounded(6.5)),
        Region(.calves, 35, 136, 12, 34),
        Region(.calves, 53, 136, 12, 34)
    ]
}

#if DEBUG
#Preview("人体肌群图") {
    BodyMapView(muscles: [.chest: 2, .triceps: 1, .shoulders: 0.6, .quads: 1, .glutes: 0.6])
        .padding()
}
#endif

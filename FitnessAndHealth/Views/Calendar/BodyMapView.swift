import SwiftUI

/// 正面 + 背面人体肌群图（解剖图风格）。练到的肌群按强度着色。
/// 形状数据见 `BodyMapGeometry`（BodyMapPaths.swift）。
struct BodyMapView: View {
    /// 肌群 → 训练量（可大于 1，表示多次/多个动作）
    var muscles: [Muscle: Double]
    var color: Color = .exerciseRing

    @Environment(\.colorScheme) private var colorScheme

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

    private func fill(for muscle: Muscle?) -> Color {
        guard let muscle else { return Color(.systemGray5) }
        if let v = muscles[muscle], v > 0 {
            return color.opacity(0.35 + 0.65 * min(v, 2) / 2)
        }
        // 深色模式下 systemGray4 与轮廓色太接近，提高一级对比
        return Color(colorScheme == .dark ? .systemGray3 : .systemGray4)
    }

    private func figure(front: Bool) -> some View {
        let box = BodyMapGeometry.viewBox
        return VStack(spacing: 4) {
            Canvas { ctx, size in
                let scale = min(size.width / box.width, size.height / box.height)
                ctx.translateBy(x: (size.width - box.width * scale) / 2, y: (size.height - box.height * scale) / 2)
                ctx.scaleBy(x: scale, y: scale)
                ctx.translateBy(x: -box.minX, y: -box.minY)
                let pt = 1 / scale   // 1pt 线宽换算到绘制坐标

                // 轮廓：头、颈、手、脚、关节等非肌肉部位保持中性色
                let silhouette = BodyMapGeometry.silhouette
                ctx.fill(silhouette, with: .color(Color(.systemGray6)))

                let separator = Color(.systemGray)
                for part in front ? BodyMapGeometry.front : BodyMapGeometry.back {
                    ctx.fill(part.path, with: .color(fill(for: part.muscle)))
                    ctx.stroke(part.path, with: .color(separator.opacity(0.45)), lineWidth: 0.5 * pt)
                }
                ctx.stroke(front ? BodyMapGeometry.frontLines : BodyMapGeometry.backLines,
                           with: .color(separator.opacity(0.45)), lineWidth: 0.5 * pt)
                ctx.stroke(silhouette, with: .color(separator.opacity(0.7)), lineWidth: 0.8 * pt)
            }
            .aspectRatio(box.width / box.height, contentMode: .fit)
            Text(front ? "正面" : "背面").font(.caption2).foregroundStyle(.secondary)
        }
    }
}

#if DEBUG
#Preview("人体肌群图") {
    BodyMapView(muscles: [.chest: 2, .triceps: 1, .shoulders: 0.6, .quads: 1, .glutes: 0.6])
        .padding()
}
#endif

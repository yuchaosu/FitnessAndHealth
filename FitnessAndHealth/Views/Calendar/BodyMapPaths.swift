import SwiftUI

/// 人体肌群图的几何数据。
///
/// 坐标系：x 0…100（身体中线 x = 50），y 0…200（头顶 → 脚底）。
/// 所有左右对称的形状只定义左半边（x < 50），再镜像得到右半边。
/// 每个形状用一串控制点描述，通过 Catmull-Rom 样条平滑闭合；带 `!` 的点为尖角。
enum BodyMapGeometry {
    /// 绘制区域（裁掉两侧空白）
    static let viewBox = CGRect(x: 8, y: 0, width: 84, height: 200)

    struct Part {
        var muscle: Muscle?
        var path: Path
    }

    // MARK: - 轮廓

    /// 半身轮廓：从头顶中点沿左侧外缘到裆部中点
    private static let halfOutline: [Pt] = [
        Pt(50, 2.5, sharp: true), Pt(45.2, 3.6), Pt(42.3, 8.5), Pt(42.2, 15), Pt(43.6, 20.5), Pt(45.6, 24),
        Pt(45.5, 28.5), Pt(43, 30.8), Pt(37, 32.2), Pt(30.5, 33.6), Pt(26.5, 36.5), Pt(24.6, 42),
        Pt(23.6, 50), Pt(22.4, 60), Pt(21, 70.5), Pt(19, 78), Pt(17.6, 88), Pt(16, 101.5),
        Pt(13.4, 106), Pt(12.6, 112), Pt(13.6, 119.5), Pt(15.8, 121), Pt(17.2, 117),
        Pt(17.6, 113.5), Pt(18.4, 116), Pt(19.6, 115.5), Pt(19.6, 109), Pt(20.4, 103.5, sharp: true),
        Pt(23.2, 91), Pt(26.2, 80), Pt(27.4, 72), Pt(28.8, 62), Pt(30.4, 54), Pt(32.4, 48.5, sharp: true),
        Pt(33.4, 57), Pt(35.6, 68), Pt(37, 77), Pt(35.6, 85), Pt(34.4, 93), Pt(33.6, 104),
        Pt(34.4, 118), Pt(36.6, 131), Pt(37.4, 140), Pt(36.2, 150), Pt(36.6, 161), Pt(39.6, 174),
        Pt(40.8, 185), Pt(39, 191.5), Pt(38.4, 195.5), Pt(41, 197.2), Pt(46, 197), Pt(47.4, 194),
        Pt(47, 186), Pt(47.8, 174), Pt(49, 160), Pt(48.6, 148), Pt(48.4, 140), Pt(48.8, 128),
        Pt(49.2, 112), Pt(50, 100, sharp: true)
    ]

    static let silhouette: Path = smooth(symmetric(halfOutline))

    // MARK: - 正面

    private static let frontHalf: [(Muscle?, [Pt])] = [
        // 斜方肌上束（颈肩之间）
        (.traps, [Pt(45.4, 26.2), Pt(44.9, 29.4), Pt(42.6, 30.9), Pt(36.4, 32.4, sharp: true), Pt(41.5, 29.8)]),
        // 三角肌前束 / 中束
        (.shoulders, [Pt(35.6, 33.4, sharp: true), Pt(31.6, 34), Pt(29.4, 37.6), Pt(28.5, 42.4), Pt(28.4, 48.2, sharp: true),
                      Pt(30.6, 44.2), Pt(33.4, 38.8)]),
        (.shoulders, [Pt(30.2, 34.3), Pt(27.2, 36.4), Pt(25.4, 40.4), Pt(24.9, 45.4), Pt(26.8, 49.2, sharp: true),
                      Pt(27.4, 42.6), Pt(28.5, 37.8)]),
        // 胸大肌（锁骨部 + 胸肋部）
        (.chest, [Pt(49.3, 34.6, sharp: true), Pt(44, 33.9), Pt(37.2, 34.3), Pt(34.4, 38.2, sharp: true),
                  Pt(40, 39.4), Pt(49.3, 40.2, sharp: true)]),
        (.chest, [Pt(49.3, 41.2, sharp: true), Pt(40, 40.4), Pt(33.9, 39.4, sharp: true), Pt(31.4, 43.2, sharp: true),
                  Pt(33.6, 46.2), Pt(37, 50.4), Pt(41.6, 53.2), Pt(45.6, 53.9), Pt(49.3, 53.2, sharp: true)]),
        // 肱二头肌 + 肱肌
        (.biceps, [Pt(29.4, 49.4), Pt(30.4, 54.6), Pt(29.4, 62), Pt(27.4, 69.4, sharp: true), Pt(25.3, 67.5),
                   Pt(25.2, 60), Pt(27, 52.4)]),
        (.biceps, [Pt(24.2, 51.4), Pt(25.4, 56.5), Pt(24.6, 63), Pt(24.8, 68.8, sharp: true), Pt(22.4, 69.4), Pt(22.6, 62)]),
        // 前臂：肱桡肌 + 屈肌群
        (.forearms, [Pt(21.4, 71.4), Pt(23.6, 72.8), Pt(22.6, 80), Pt(20.4, 90), Pt(18.2, 99.5, sharp: true),
                     Pt(17.6, 92), Pt(18.6, 80.5)]),
        (.forearms, [Pt(24.9, 72.4), Pt(27.2, 72.6), Pt(26.4, 79), Pt(23.8, 88), Pt(20.6, 99.5, sharp: true),
                     Pt(19.6, 99.6, sharp: true), Pt(21.4, 90), Pt(23.6, 80)]),
        // 前锯肌（三指）
        (.obliques, [Pt(33.6, 50.2), Pt(37.4, 53.2), Pt(37.6, 55.2), Pt(34.2, 53.6)]),
        (.obliques, [Pt(34.2, 54.8), Pt(38.2, 57.2), Pt(38.4, 59.2), Pt(34.8, 58.2)]),
        (.obliques, [Pt(34.8, 59.4), Pt(38.8, 61.2), Pt(39, 63.2), Pt(35.4, 62.8)]),
        // 腹外斜肌
        (.obliques, [Pt(40.6, 60.6), Pt(42.2, 61.6), Pt(42.4, 70), Pt(42.6, 81), Pt(44.2, 88.4, sharp: true),
                     Pt(39.6, 86.6), Pt(36.4, 82), Pt(36.6, 75), Pt(35.8, 68), Pt(36.4, 64.8), Pt(39.8, 64.6)]),
        // 腹直肌：3 排“六块” + 下腹
        (.abs, abSegment(top: 54.9, bottom: 61.5, outerTop: 43.2, outerBottom: 43.3)),
        (.abs, abSegment(top: 62.4, bottom: 68.8, outerTop: 43.3, outerBottom: 43.4)),
        (.abs, abSegment(top: 69.7, bottom: 76.4, outerTop: 43.4, outerBottom: 43.6)),
        (.abs, [Pt(49.2, 77.3, sharp: true), Pt(43.7, 77.3, sharp: true), Pt(44, 84), Pt(45.6, 90.5),
                Pt(49.2, 94.5, sharp: true)]),
        // 内收肌（中性）
        (nil, [Pt(44.6, 96.4), Pt(48.9, 100.4), Pt(48.8, 107), Pt(47.4, 112.6, sharp: true), Pt(46, 106),
               Pt(45, 100.6)]),
        // 股四头肌：股直肌 / 股外侧肌 / 股内侧肌（泪滴）
        (.quads, [Pt(41, 95.2, sharp: true), Pt(43.2, 99.6), Pt(44.8, 108), Pt(45.3, 118), Pt(44.8, 127),
                  Pt(43.4, 134.2, sharp: true), Pt(41.2, 127), Pt(39.6, 117), Pt(39.4, 106), Pt(39.9, 99.6)]),
        (.quads, [Pt(37.4, 93.4), Pt(38.6, 98), Pt(38.4, 108), Pt(38.6, 119), Pt(40.4, 129), Pt(42.2, 136.4, sharp: true),
                  Pt(39.2, 136.6), Pt(36.4, 130), Pt(34.6, 120), Pt(34.3, 108), Pt(35, 99)]),
        (.quads, [Pt(46.8, 113.6), Pt(48.4, 120), Pt(48.5, 129), Pt(47.2, 136.4), Pt(45, 138), Pt(44.2, 135.4),
                  Pt(45.6, 128), Pt(46.2, 120.5)]),
        // 髌骨（中性）
        (nil, [Pt(41.6, 137.8), Pt(44.6, 137.6), Pt(45.2, 141), Pt(43.2, 143.6), Pt(41.2, 141.4)]),
        // 小腿前：胫骨前肌 + 腓肠肌内侧头 + 比目鱼肌
        (.calves, [Pt(39.6, 145), Pt(42, 146.2), Pt(42.8, 157), Pt(42.6, 170), Pt(42.6, 180.5, sharp: true),
                   Pt(41.4, 179), Pt(39.6, 167), Pt(37.6, 155), Pt(37.8, 148)]),
        (.calves, [Pt(45.4, 145.6), Pt(48.2, 150), Pt(48.4, 160), Pt(46.8, 169.5, sharp: true), Pt(45.2, 162),
                   Pt(44.6, 152)]),
        (.calves, [Pt(46, 171.4), Pt(47.4, 171), Pt(47, 178), Pt(45.6, 182, sharp: true), Pt(45.2, 176)])
    ]

    static let front: [Part] = build(frontHalf)

    // MARK: - 背面

    private static let backHalf: [(Muscle?, [Pt])] = [
        // 斜方肌：上 / 中 / 下束（风筝形）
        (.traps, [Pt(49.3, 22.5, sharp: true), Pt(46.6, 25.4), Pt(45.4, 29.6), Pt(40, 31.8), Pt(32.6, 34.4, sharp: true),
                  Pt(38, 35.6), Pt(44, 36.4), Pt(49.3, 37.4, sharp: true)]),
        (.traps, [Pt(49.3, 38.4, sharp: true), Pt(43.6, 37.4), Pt(36.6, 36.6, sharp: true), Pt(39.2, 41.6),
                  Pt(44.2, 45), Pt(49.3, 46.8, sharp: true)]),
        (.traps, [Pt(49.3, 47.8, sharp: true), Pt(44.4, 46), Pt(40.4, 43.4, sharp: true), Pt(42.4, 51),
                  Pt(45.6, 58), Pt(49.3, 64.5, sharp: true)]),
        // 三角肌后束 + 中束
        (.shoulders, [Pt(31.8, 35.4), Pt(27.4, 37.2), Pt(25.2, 42.4), Pt(25, 48), Pt(26.8, 51.6, sharp: true),
                      Pt(29.2, 46.4), Pt(32.6, 41), Pt(35.4, 37.4)]),
        // 冈下肌（肩袖）→ 肩
        (.shoulders, [Pt(36.6, 38.2), Pt(40.2, 42.6), Pt(41.2, 47.4), Pt(37.6, 48.6), Pt(34.4, 46.4), Pt(33.6, 42)]),
        // 大圆肌 → 背阔肌
        (.lats, [Pt(33.4, 47.6), Pt(38, 49.4), Pt(40.6, 49.2), Pt(37.8, 52.4), Pt(32.6, 51.2)]),
        // 背阔肌
        (.lats, [Pt(33, 52.6), Pt(37.8, 53.8), Pt(41.4, 52.4), Pt(44.6, 59.6), Pt(47.8, 66.4, sharp: true),
                 Pt(44.4, 70), Pt(42.8, 76), Pt(40.4, 81.6, sharp: true), Pt(37.2, 78), Pt(35, 68), Pt(33.4, 59)]),
        // 竖脊肌
        (.lowerBack, [Pt(48.4, 67.4), Pt(49.2, 70.4), Pt(49.2, 88.6), Pt(47.6, 91.6), Pt(45.4, 89.6),
                      Pt(44.6, 82), Pt(45.4, 73)]),
        // 腹外斜肌（背侧可见部分）
        (.obliques, [Pt(36.8, 80.4), Pt(40.6, 83.4), Pt(43.4, 87.4), Pt(39, 88.8), Pt(35.8, 88)]),
        // 臀中肌 + 臀大肌
        (.glutes, [Pt(35.6, 89.4), Pt(40.4, 89.8), Pt(44.2, 91.6), Pt(40.6, 95.4), Pt(36.2, 98.6, sharp: true),
                   Pt(34.8, 94)]),
        (.glutes, [Pt(45.2, 92.6), Pt(49.2, 93.2), Pt(49.2, 100), Pt(48.6, 109.4), Pt(44.2, 112), Pt(38.8, 110),
                   Pt(35.4, 105), Pt(36.4, 99.4), Pt(40.6, 96.4)]),
        // 腘绳肌：股二头肌 / 半腱肌
        (.hamstrings, [Pt(37.4, 112.8), Pt(41.4, 113.4), Pt(42.8, 124), Pt(42.4, 133), Pt(41.6, 138.4, sharp: true),
                       Pt(38.8, 134), Pt(35.8, 124), Pt(35.2, 116)]),
        (.hamstrings, [Pt(42.8, 113.2), Pt(47.8, 112), Pt(48.6, 120), Pt(47.6, 131), Pt(44.6, 138.4, sharp: true),
                       Pt(43.8, 126)]),
        // 小腿：腓肠肌外侧头 / 内侧头 + 比目鱼肌
        (.calves, [Pt(38.6, 141.2), Pt(42.4, 142.2), Pt(43, 152), Pt(42.4, 163.4, sharp: true), Pt(39, 158),
                   Pt(36.8, 150)]),
        (.calves, [Pt(43.8, 142.2), Pt(47.6, 142.4), Pt(48.6, 151), Pt(47.2, 162), Pt(44.2, 166, sharp: true),
                   Pt(43.6, 153)]),
        (.calves, [Pt(37.2, 156.8), Pt(40, 162.2), Pt(42.6, 167), Pt(43, 174), Pt(41.6, 177.6, sharp: true),
                   Pt(39.4, 170), Pt(37.4, 162)]),
        (.calves, [Pt(48.6, 157.4), Pt(48.2, 166), Pt(46.2, 175), Pt(44.6, 178.4, sharp: true), Pt(44.4, 172),
                   Pt(46.4, 166.4)]),
        // 三头肌：外侧头 + 长头（马蹄形）
        (.triceps, [Pt(24.9, 50.2), Pt(26.8, 52.8), Pt(26.6, 60), Pt(25.6, 66.8, sharp: true), Pt(23, 63.4),
                    Pt(23.2, 55)]),
        (.triceps, [Pt(28.4, 51.4), Pt(31.2, 50.4), Pt(30.4, 57.6), Pt(28.8, 64), Pt(26.6, 67.4, sharp: true),
                    Pt(27.6, 59)]),        // 前臂：肱桡肌 + 伸肌群
        (.forearms, [Pt(21.2, 72), Pt(23.6, 73.6), Pt(22.4, 82), Pt(19.8, 92), Pt(17.8, 99.6, sharp: true),
                     Pt(17.6, 91), Pt(18.8, 80)]),
        (.forearms, [Pt(24.8, 72.6), Pt(27.1, 72.8), Pt(26.2, 80), Pt(23.4, 89.4), Pt(20.4, 99.6, sharp: true),
                     Pt(19.4, 99.4, sharp: true), Pt(21, 91), Pt(23.4, 81)])
    ]

    static let back: [Part] = build(backHalf)

    // MARK: - 辅助线（不着色，仅描边）

    /// 正面：锁骨、胸骨中线
    static let frontLines: Path = {
        var p = Path()
        for s in [1.0, -1.0] {
            p.move(to: mx(46.4, 31.6, s))
            p.addQuadCurve(to: mx(36.2, 32.8, s), control: mx(41, 33.2, s))
        }
        return p
    }()

    /// 背面：脊柱线、肩胛骨下角
    static let backLines: Path = {
        var p = Path()
        p.move(to: CGPoint(x: 50, y: 24))
        p.addLine(to: CGPoint(x: 50, y: 92))
        return p
    }()

    // MARK: - 实现

    struct Pt {
        var x: Double, y: Double, sharp: Bool
        init(_ x: Double, _ y: Double, sharp: Bool = false) { self.x = x; self.y = y; self.sharp = sharp }
        var mirrored: Pt { Pt(100 - x, y, sharp: sharp) }
        var cg: CGPoint { CGPoint(x: x, y: y) }
    }

    private static func mx(_ x: Double, _ y: Double, _ side: Double) -> CGPoint {
        CGPoint(x: 50 + (x - 50) * side, y: y)
    }

    /// 腹直肌一节（左侧），内缘贴近白线
    private static func abSegment(top: Double, bottom: Double, outerTop: Double, outerBottom: Double) -> [Pt] {
        let mid = (top + bottom) / 2
        return [
            Pt(49.2, top, sharp: true), Pt(outerTop + 0.4, top + 0.2, sharp: true),
            Pt(outerTop - 0.2, mid), Pt(outerBottom + 0.4, bottom, sharp: true), Pt(49.2, bottom, sharp: true)
        ]
    }

    /// 半边点列（从中线到中线）+ 镜像 → 完整闭合点列
    private static func symmetric(_ half: [Pt]) -> [Pt] {
        half + half.dropFirst().dropLast().reversed().map(\.mirrored)
    }

    private static func build(_ half: [(Muscle?, [Pt])]) -> [Part] {
        half.flatMap { muscle, pts in
            [Part(muscle: muscle, path: smooth(pts)), Part(muscle: muscle, path: smooth(pts.reversed().map(\.mirrored)))]
        }
    }

    /// 闭合 Catmull-Rom 样条（尖角点不做切线平滑）
    private static func smooth(_ pts: [Pt]) -> Path {
        var path = Path()
        let n = pts.count
        guard n > 2 else { return path }
        func p(_ i: Int) -> Pt { pts[(i % n + n) % n] }
        path.move(to: pts[0].cg)
        for i in 0..<n {
            let p0 = p(i - 1), p1 = p(i), p2 = p(i + 1), p3 = p(i + 2)
            let k = 1.0 / 6.0
            let c1 = p1.sharp ? p1.cg : CGPoint(x: p1.x + (p2.x - p0.x) * k, y: p1.y + (p2.y - p0.y) * k)
            let c2 = p2.sharp ? p2.cg : CGPoint(x: p2.x - (p3.x - p1.x) * k, y: p2.y - (p3.y - p1.y) * k)
            path.addCurve(to: p2.cg, control1: c1, control2: c2)
        }
        path.closeSubpath()
        return path
    }
}

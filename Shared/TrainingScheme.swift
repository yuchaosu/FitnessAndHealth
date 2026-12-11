import Foundation

/// 训练方式（每个动作可选）
enum TrainingScheme: String, Codable, CaseIterable, Identifiable, Sendable {
    case straight, pyramidUp, pyramidDown, dropSet, restPause, superset
    var id: String { rawValue }

    var title: String {
        switch self {
        case .straight: return "常规组"
        case .pyramidUp: return "递增组"
        case .pyramidDown: return "递减组"
        case .dropSet: return "力竭递减组"
        case .restPause: return "休息暂停"
        case .superset: return "超级组"
        }
    }

    var detail: String {
        switch self {
        case .straight: return "每组重量、次数相同"
        case .pyramidUp: return "金字塔：重量逐组增加、次数逐组减少，最后一组最重"
        case .pyramidDown: return "倒金字塔：第一组最重，之后逐组减重、加次数"
        case .dropSet: return "最后一组力竭后立刻减重约 20% 继续，连做两次"
        case .restPause: return "最后一组力竭后休息约 15 秒，再做几次，重复两次"
        case .superset: return "和下一个动作连着做，中间不休息，做完一轮再休息"
        }
    }

    var symbol: String {
        switch self {
        case .straight: return "equal"
        case .pyramidUp: return "chart.bar.fill"
        case .pyramidDown: return "chart.bar.xaxis"
        case .dropSet: return "arrow.down.right"
        case .restPause: return "pause.circle"
        case .superset: return "link"
        }
    }

    /// 一组的设置
    struct PlannedSet: Equatable {
        var kind: WatchSetKind
        var weight: Double
        var reps: Int
    }

    /// 按训练方式生成各组。baseWeight：目标次数下的正式组重量（公斤）；sets：正式组数
    func sets(baseWeight w: Double, reps r: Int, sets n: Int, round: (Double) -> Double) -> [PlannedSet] {
        let n = max(1, n), r = max(1, r)
        switch self {
        case .straight, .superset:
            return Array(repeating: PlannedSet(kind: .working, weight: w, reps: r), count: n)
        case .pyramidUp:
            return (0..<n).map { i in
                let f = n == 1 ? 1 : 0.8 + 0.2 * Double(i) / Double(n - 1)
                return PlannedSet(kind: .working, weight: round(w * f), reps: r + 2 * (n - 1 - i))
            }
        case .pyramidDown:
            return (0..<n).map { i in
                PlannedSet(kind: .working, weight: round(w * max(0.7, 1 - 0.1 * Double(i))), reps: r + 2 * i)
            }
        case .dropSet:
            return Array(repeating: PlannedSet(kind: .working, weight: w, reps: r), count: n)
                + [PlannedSet(kind: .drop, weight: round(w * 0.8), reps: r), PlannedSet(kind: .drop, weight: round(w * 0.64), reps: r)]
        case .restPause:
            let mini = max(2, r / 3)
            return Array(repeating: PlannedSet(kind: .working, weight: w, reps: r), count: n)
                + [PlannedSet(kind: .failure, weight: w, reps: mini), PlannedSet(kind: .failure, weight: w, reps: mini)]
        }
    }

    /// 按历史估算的 1RM 预测目标次数下的重量（Epley 反推，并留 1–2 次余力，约 95%）
    static func predictedWeight(e1RM: Double, reps: Int) -> Double {
        guard e1RM > 0, reps > 0 else { return 0 }
        return e1RM / (1 + Double(reps) / 30) * 0.95
    }

    /// 从组的记录估算 1RM（Epley，只看正式组）
    static func e1RM(_ sets: [(weight: Double, reps: Int)]) -> Double {
        sets.map { $0.weight * (1 + Double($0.reps) / 30) }.max() ?? 0
    }
}

import Foundation

/// 重量单位：数据一律按公斤保存，只在显示和输入时换算
enum WeightUnit: String, Codable, CaseIterable, Identifiable, Sendable {
    case kg, lb
    var id: String { rawValue }

    static let defaultsKey = "weight_unit"
    static let lbPerKg = 2.20462262

    static var current: WeightUnit {
        WeightUnit(rawValue: UserDefaults.standard.string(forKey: defaultsKey) ?? "") ?? .kg
    }

    var title: String { self == .kg ? "公斤（kg）" : "磅（lb）" }
    var symbol: String { rawValue }

    func fromKg(_ kg: Double) -> Double { self == .kg ? kg : kg * Self.lbPerKg }
    func toKg(_ v: Double) -> Double { self == .kg ? v : v / Self.lbPerKg }

    /// 表冠微调步长：0.5 公斤 / 1 磅
    var fineStep: Double { self == .kg ? 0.5 : 1 }

    /// 加减按钮的步长：公斤用计划里的步长（2.5 / 1），磅换成常见杠铃片 5 / 2.5 磅
    func coarseStep(kgStep: Double) -> Double { self == .kg ? kgStep : (kgStep >= 2.5 ? 5 : 2.5) }

    /// 输入范围
    func range(kg: ClosedRange<Double>) -> ClosedRange<Double> { fromKg(kg.lowerBound)...fromKg(kg.upperBound) }

    /// 数值文字（去掉多余小数，磅保留到 0.1）
    func number(_ kg: Double) -> String {
        let v = fromKg(kg)
        let r = (v * 10).rounded() / 10
        return r.truncatingRemainder(dividingBy: 1) == 0 ? String(Int(r)) : String(format: "%.1f", r)
    }

    /// "60 kg" / "132.3 lb"
    func text(_ kg: Double, space: Bool = true) -> String { number(kg) + (space ? " " : "") + symbol }

    /// 输入后换回公斤时，消除换算误差（例如 135 lb → 61.235 kg 保留 3 位小数）
    func kgFromInput(_ v: Double) -> Double { (toKg(v) * 1000).rounded() / 1000 }
}

extension Double {
    /// 按当前单位显示重量："60 kg" / "132.3 lb"
    var weightText: String { WeightUnit.current.text(self) }
    /// 只有数值
    var weightNumber: String { WeightUnit.current.number(self) }
}

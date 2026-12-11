import Foundation
import Vision
import UIKit

/// 成分表/条码读取结果（已统一为每 100 g）
struct LabelReading: Equatable {
    var name = ""
    var brand = ""
    var barcode = ""
    var per100 = Per100(kcal: 0, protein: 0, carbs: 0, fat: 0)
    var sugar: Double?
    var sodiumMg: Double?
    /// 每份克数（成分表按"每份"标注或条码数据提供时）
    var servingGrams: Double?
    var basis = "每100克"
    var warnings: [String] = []
    var source: IngredientSource = .label
    var found: Set<String> = []
}

/// 中国预包装食品营养标签（GB 28050）规则解析，不依赖 LLM
enum NutritionLabelParser {
    /// 识别出的一行文字（同一行的多个文本块已按 x 顺序拼接）
    static func parse(lines: [String]) -> LabelReading {
        var r = LabelReading()
        let all = lines.map(normalize)
        let joined = all.joined(separator: " ")

        // 1. 判断基准：每 100 g / 100 mL / 每份（xx 克）
        var perServing: Double?
        if let m = firstMatch(#"每\s*份[^0-9]{0,6}([0-9]+(?:\.[0-9]+)?)\s*(克|g|毫升|ml)"#, in: joined) {
            perServing = Double(m[1])
            r.basis = "每份 \(m[1])\(m[2])"
        } else if joined.range(of: #"每\s*份"#, options: .regularExpression) != nil,
                  joined.range(of: #"(每\s*)?100\s*(克|g|毫升|ml)"#, options: [.regularExpression, .caseInsensitive]) == nil {
            r.basis = "每份"
            r.warnings.append("成分表按\"每份\"标注但没识别到每份克数，请手动填写份量后核对数值。")
        } else if joined.range(of: #"100\s*(毫升|ml)"#, options: [.regularExpression, .caseInsensitive]) != nil {
            r.basis = "每100毫升"
        }

        // 2. 逐行取值
        var energyKJ: Double?, energyKcal: Double?
        for line in all {
            if line.contains("能量") || line.contains("热量") {
                if let v = value(in: line, units: ["千卡", "kcal", "大卡"]) { energyKcal = v }
                if let v = value(in: line, units: ["千焦", "kj"]) { energyKJ = v }
                continue
            }
            if line.contains("蛋白质") {
                if let v = value(in: line, units: ["克", "g"]) { r.per100.protein = v; r.found.insert("protein") }
            } else if line.contains("脂肪"), !line.contains("饱和"), !line.contains("反式") {
                if r.found.contains("fat") { continue }
                if let v = value(in: line, units: ["克", "g"]) { r.per100.fat = v; r.found.insert("fat") }
            } else if line.contains("碳水") {
                if let v = value(in: line, units: ["克", "g"]) { r.per100.carbs = v; r.found.insert("carbs") }
            } else if line.range(of: #"^[\-—–一\s]*(糖|乳糖)"#, options: .regularExpression) != nil {
                if let v = value(in: line, units: ["克", "g"]) { r.sugar = v }
            } else if line.contains("钠") {
                if let v = value(in: line, units: ["毫克", "mg"]) { r.sodiumMg = v }
                else if let v = value(in: line, units: ["克", "g"]) { r.sodiumMg = v * 1000 }
            }
        }
        if let k = energyKcal { r.per100.kcal = k; r.found.insert("energy") }
        else if let kj = energyKJ { r.per100.kcal = kj / 4.184; r.found.insert("energy") }

        // 3. 每份 → 每 100 g
        if let s = perServing, s > 0 {
            let k = 100 / s
            r.per100 = Per100(kcal: r.per100.kcal * k, protein: r.per100.protein * k,
                              carbs: r.per100.carbs * k, fat: r.per100.fat * k)
            r.sugar = r.sugar.map { $0 * k }
            r.sodiumMg = r.sodiumMg.map { $0 * k }
            r.servingGrams = s
        }

        // 4. 校验
        for (key, label) in [("energy", "能量"), ("protein", "蛋白质"), ("fat", "脂肪"), ("carbs", "碳水化合物")]
        where !r.found.contains(key) {
            r.warnings.append("没识别到\(label)，请手动补充。")
        }
        if r.found.contains("energy") {
            let p = r.per100
            let computed = p.protein * 4 + p.carbs * 4 + p.fat * 9
            if computed > 0, abs(computed - p.kcal) / max(p.kcal, 1) > 0.2 {
                r.warnings.append("能量（\(Int(p.kcal)) 千卡）与三大营养素推算值（\(Int(computed)) 千卡）相差较大，可能识别有误，请核对。")
            }
        }
        return r
    }

    /// 在一行中找"数字 + 指定单位"
    static func value(in line: String, units: [String]) -> Double? {
        let unitAlt = units.map { NSRegularExpression.escapedPattern(for: $0) }.joined(separator: "|")
        guard let m = firstMatch(#"([0-9]+(?:\.[0-9]+)?)\s*(?:"# + unitAlt + ")", in: line, caseInsensitive: true) else {
            return nil
        }
        return Double(m[1])
    }

    static func normalize(_ s: String) -> String {
        var t = s.replacingOccurrences(of: "，", with: ",")
            .replacingOccurrences(of: "：", with: ":")
            .replacingOccurrences(of: "（", with: "(")
            .replacingOccurrences(of: "）", with: ")")
        // 小数逗号：6,5g → 6.5g
        t = t.replacingOccurrences(of: #"(\d),(\d)"#, with: "$1.$2", options: .regularExpression)
        // OCR 常把 0 识别成 O/o
        t = t.replacingOccurrences(of: #"(?<=\d)[Oo]|[Oo](?=\.\d)"#, with: "0", options: .regularExpression)
        return t
    }

    private static func firstMatch(_ pattern: String, in s: String, caseInsensitive: Bool = true) -> [String]? {
        guard let re = try? NSRegularExpression(pattern: pattern, options: caseInsensitive ? [.caseInsensitive] : []),
              let m = re.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) else { return nil }
        return (0..<m.numberOfRanges).map { i in
            Range(m.range(at: i), in: s).map { String(s[$0]) } ?? ""
        }
    }
}

/// 设备端文字识别（Apple Vision，支持简体中文，离线）
enum TextRecognizer {
    static func lines(in image: UIImage) async throws -> [String] {
        guard let cg = image.cgImage else { return [] }
        let orientation = CGImagePropertyOrientation(image.imageOrientation)
        return try await withCheckedThrowingContinuation { cont in
            let request = VNRecognizeTextRequest { req, err in
                if let err { cont.resume(throwing: err); return }
                let obs = (req.results as? [VNRecognizedTextObservation]) ?? []
                cont.resume(returning: groupIntoLines(obs))
            }
            request.recognitionLevel = .accurate
            request.recognitionLanguages = ["zh-Hans", "en-US"]
            request.usesLanguageCorrection = true
            DispatchQueue.global(qos: .userInitiated).async {
                do { try VNImageRequestHandler(cgImage: cg, orientation: orientation).perform([request]) }
                catch { cont.resume(throwing: error) }
            }
        }
    }

    /// 成分表是表格：同一行的"项目 / 数值 / NRV%"会被识别成多个文本块，按纵坐标归并成行
    static func groupIntoLines(_ obs: [VNRecognizedTextObservation]) -> [String] {
        let items = obs.compactMap { o -> (CGRect, String)? in
            guard let t = o.topCandidates(1).first?.string else { return nil }
            return (o.boundingBox, t)
        }
        .sorted { $0.0.midY > $1.0.midY }

        var rows: [[(CGRect, String)]] = []
        for item in items {
            if let last = rows.last, let ref = last.first,
               abs(ref.0.midY - item.0.midY) < max(ref.0.height, item.0.height) * 0.6 {
                rows[rows.count - 1].append(item)
            } else {
                rows.append([item])
            }
        }
        return rows.map { $0.sorted { $0.0.minX < $1.0.minX }.map(\.1).joined(separator: " ") }
    }
}

extension CGImagePropertyOrientation {
    init(_ o: UIImage.Orientation) {
        switch o {
        case .up: self = .up
        case .down: self = .down
        case .left: self = .left
        case .right: self = .right
        case .upMirrored: self = .upMirrored
        case .downMirrored: self = .downMirrored
        case .leftMirrored: self = .leftMirrored
        case .rightMirrored: self = .rightMirrored
        @unknown default: self = .up
        }
    }
}

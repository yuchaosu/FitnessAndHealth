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
    var saturatedFat: Double?
    var transFat: Double?
    var cholesterolMg: Double?
    var fiber: Double?
    var addedSugar: Double?
    /// 每份克数（成分表按"每份"标注或条码数据提供时）
    var servingGrams: Double?
    var basis = "每100克"
    var warnings: [String] = []
    var source: IngredientSource = .label
    var found: Set<String> = []
    /// 识别到的标签格式
    var format = "中国营养成分表"
    /// 标签上印的千焦（原样，未换算）
    var energyKJ: Double?

    /// 标签是按"每份 xx 克"标注的（per100 已换算，显示时要换回标签上的数）
    var isPerServing: Bool { basis.hasPrefix("每份") && (servingGrams ?? 0) > 0 }
    /// 每 100 g 的数值 → 标签上印的数值
    func printed(_ per100Value: Double) -> Double {
        isPerServing ? per100Value * (servingGrams ?? 100) / 100 : per100Value
    }

    var extras: NutrientExtras {
        NutrientExtras(sugar: sugar ?? -1, sodiumMg: sodiumMg ?? -1, saturatedFat: saturatedFat ?? -1,
                       transFat: transFat ?? -1, cholesterolMg: cholesterolMg ?? -1, fiber: fiber ?? -1,
                       addedSugar: addedSugar ?? -1)
    }

    /// 把"每份"数值换算为每 100 g
    mutating func scale(perServing grams: Double) {
        guard grams > 0 else { return }
        let k = 100 / grams
        per100 = Per100(kcal: per100.kcal * k, protein: per100.protein * k, carbs: per100.carbs * k, fat: per100.fat * k)
        sugar = sugar.map { $0 * k }
        sodiumMg = sodiumMg.map { $0 * k }
        saturatedFat = saturatedFat.map { $0 * k }
        transFat = transFat.map { $0 * k }
        cholesterolMg = cholesterolMg.map { $0 * k }
        fiber = fiber.map { $0 * k }
        addedSugar = addedSugar.map { $0 * k }
        servingGrams = grams
    }
}

/// 营养标签规则解析（不依赖 LLM）：自动区分中国 GB 28050 营养成分表与美国 FDA Nutrition Facts
enum NutritionLabelParser {
    /// 识别出的一行文字（同一行的多个文本块已按 x 顺序拼接）
    static func parse(lines: [String]) -> LabelReading {
        let joined = lines.joined(separator: " ").lowercased()
        let isUS = joined.contains("nutrition facts") || joined.contains("serving size")
            || (joined.contains("calories") && joined.contains("total fat"))
        let hasChinese = lines.contains { $0.contains("能量") || $0.contains("蛋白质") }
        return isUS && !hasChinese ? parseUS(lines: lines) : parseChina(lines: lines)
    }

    /// 美国 FDA Nutrition Facts：数值按每份（Serving size）标注
    static func parseUS(lines: [String]) -> LabelReading {
        var r = LabelReading()
        r.format = "美国 Nutrition Facts"
        let all = lines.map(normalize)
        let joined = all.joined(separator: " ")

        // 每份克数：Serving size 2/3 cup (55g) / 1 bar (40 g) / 8 fl oz (240mL)
        if let m = firstMatch(#"serving\s*size[^0-9(]*[^(]*\(\s*([0-9]+(?:\.[0-9]+)?)\s*(g|ml)\s*\)"#, in: joined)
            ?? firstMatch(#"serving\s*size\D{0,20}?([0-9]+(?:\.[0-9]+)?)\s*(g|ml)\b"#, in: joined) {
            r.servingGrams = Double(m[1])
            r.basis = "每份 \(m[1])\(m[2])"
        } else {
            r.basis = "每份"
        }

        for line in all {
            let l = line.lowercased()
            func g() -> Double? { value(in: line, units: ["g"]) }
            if l.contains("calories"), !l.contains("from fat"), r.per100.kcal == 0 {
                if let m = firstMatch(#"calories\D{0,12}([0-9]+(?:\.[0-9]+)?)"#, in: line) {
                    r.per100.kcal = Double(m[1]) ?? 0
                    r.found.insert("energy")
                }
            } else if l.contains("saturated") {
                r.saturatedFat = g()
            } else if l.contains("trans") {
                r.transFat = g()
            } else if l.contains("total fat") || (l.hasPrefix("fat") && r.found.contains("fat") == false) {
                if let v = g() { r.per100.fat = v; r.found.insert("fat") }
            } else if l.contains("cholesterol") {
                r.cholesterolMg = value(in: line, units: ["mg"])
            } else if l.contains("sodium") {
                r.sodiumMg = value(in: line, units: ["mg"]) ?? value(in: line, units: ["g"]).map { $0 * 1000 }
            } else if l.contains("fiber") {
                r.fiber = g()
            } else if l.contains("added sugar") {
                if let m = firstMatch(#"([0-9]+(?:\.[0-9]+)?)\s*g"#, in: line) { r.addedSugar = Double(m[1]) }
            } else if l.contains("sugar") {
                r.sugar = g()
            } else if l.contains("carbohydrate") || l.contains("total carb") {
                if let v = g() { r.per100.carbs = v; r.found.insert("carbs") }
            } else if l.contains("protein") {
                if let v = g() { r.per100.protein = v; r.found.insert("protein") }
            }
        }

        if let s = r.servingGrams { r.scale(perServing: s) }
        else { r.warnings.append("没识别到每份克数（Serving size 括号里的 g），请手动填写份量后核对数值。") }
        validate(&r)
        return r
    }

    /// 中国预包装食品营养标签（GB 28050）
    static func parseChina(lines: [String]) -> LabelReading {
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
                if let v = value(in: line, units: ["千焦", "kj"]) { energyKJ = v; r.energyKJ = v }
                continue
            }
            if line.contains("蛋白质") {
                if let v = value(in: line, units: ["克", "g"]) { r.per100.protein = v; r.found.insert("protein") }
            } else if line.contains("饱和脂肪") && !line.contains("不饱和") {
                r.saturatedFat = value(in: line, units: ["克", "g"])
            } else if line.contains("反式脂肪") {
                r.transFat = value(in: line, units: ["克", "g"])
            } else if line.contains("胆固醇") {
                r.cholesterolMg = value(in: line, units: ["毫克", "mg"])
            } else if line.contains("脂肪"), !line.contains("饱和"), !line.contains("反式") {
                if r.found.contains("fat") { continue }
                if let v = value(in: line, units: ["克", "g"]) { r.per100.fat = v; r.found.insert("fat") }
            } else if line.contains("碳水") {
                if let v = value(in: line, units: ["克", "g"]) { r.per100.carbs = v; r.found.insert("carbs") }
            } else if line.contains("膳食纤维") {
                r.fiber = value(in: line, units: ["克", "g"])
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
        if let s = perServing { r.scale(perServing: s) }
        validate(&r)
        return r
    }

    static func validate(_ r: inout LabelReading) {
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
        // 美国标签上的 "Og" / "Omg"（0 被识别成字母 O）
        t = t.replacingOccurrences(of: #"(?<=\s)[Oo](?=\s?m?g\b)"#, with: "0", options: .regularExpression)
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
            // 请求在后台线程内创建、配置和执行，不跨线程传递（VNRecognizeTextRequest 不是 Sendable）
            DispatchQueue.global(qos: .userInitiated).async {
                let request = VNRecognizeTextRequest { req, err in
                    if let err { cont.resume(throwing: err); return }
                    let obs = (req.results as? [VNRecognizedTextObservation]) ?? []
                    // Vision 坐标按显示方向归一化；横竖方向对调时宽高也对调
                    let sideways = [.left, .right, .leftMirrored, .rightMirrored].contains(orientation)
                    let w = CGFloat(sideways ? cg.height : cg.width), h = CGFloat(sideways ? cg.width : cg.height)
                    cont.resume(returning: groupIntoLines(obs, aspect: h > 0 ? w / h : 1))
                }
                request.recognitionLevel = .accurate
                request.recognitionLanguages = ["zh-Hans", "en-US"]
                request.usesLanguageCorrection = true
                do { try VNImageRequestHandler(cgImage: cg, orientation: orientation).perform([request]) }
                catch { cont.resume(throwing: error) }
            }
        }
    }

    /// 成分表是表格：同一行的"项目 / 数值 / NRV%"会被识别成多个文本块，按纵坐标归并成行
    static func groupIntoLines(_ obs: [VNRecognizedTextObservation], aspect: CGFloat = 1) -> [String] {
        groupIntoLines(obs.compactMap { o -> TextBlock? in
            guard let t = o.topCandidates(1).first?.string else { return nil }
            return TextBlock(text: t, box: o.boundingBox, bottomLeft: o.bottomLeft, bottomRight: o.bottomRight)
        }, aspect: aspect)
    }

    struct TextBlock {
        var text: String
        /// Vision 归一化坐标（原点在左下）
        var box: CGRect
        var bottomLeft: CGPoint
        var bottomRight: CGPoint
    }

    /// 拍歪的照片：同一行左右两端高度不同。估计整张标签的倾斜后，把每块中心沿斜率"拉平"再按纵坐标归行；
    /// 行的参考高度取已归入块的平均值。
    /// 估计倾斜（按真实宽高比换算后的 dy/dx，aspect = 宽/高）。短词的角点常是水平的，不可靠；
    /// 改用"块与块中心连线"投票：同一行左右两块的连线斜率都相同，会聚成众数；跨行的连线斜率分散。
    /// 只考虑约 ±10° 以内的倾斜。
    static func estimateSlope(_ blocks: [TextBlock], aspect: CGFloat = 1) -> CGFloat {
        let binWidth: CGFloat = 0.01, limit: CGFloat = 0.18
        var votes: [Int: [CGFloat]] = [:]
        for i in blocks.indices {
            for j in blocks.indices where j != i {
                let a = blocks[i].box, b = blocks[j].box
                let dx = b.midX - a.midX
                // 只比较水平方向隔得足够开、高度相近（同一字号）的两块
                guard dx > 0.15, abs(a.height - b.height) < max(a.height, b.height) * 0.5 else { continue }
                let sl = (b.midY - a.midY) / (dx * aspect)
                guard abs(sl) < limit else { continue }
                votes[Int((sl / binWidth).rounded()), default: []].append(sl)
            }
        }
        guard let best = votes.max(by: { l, r in
            // 票数多者胜；票数相同取更接近水平的
            l.value.count != r.value.count ? l.value.count < r.value.count : abs(l.key) > abs(r.key)
        }) else { return 0 }
        // 合并相邻两格的票，取平均
        let near = (best.key - 1...best.key + 1).flatMap { votes[$0] ?? [] }
        return near.reduce(0, +) / CGFloat(near.count)
    }

    static func groupIntoLines(_ blocks: [TextBlock], aspect: CGFloat = 1) -> [String] {
        let slope = estimateSlope(blocks, aspect: aspect)
        func level(_ b: TextBlock) -> CGFloat { b.box.midY - slope * b.box.midX * aspect }

        var rows: [(y: CGFloat, height: CGFloat, items: [TextBlock])] = []
        for b in blocks.sorted(by: { level($0) > level($1) }) {
            let y = level(b)
            if let last = rows.last, abs(last.y - y) < max(last.height, b.box.height) * 0.6 {
                let n = CGFloat(last.items.count)
                rows[rows.count - 1].y = (last.y * n + y) / (n + 1)
                rows[rows.count - 1].items.append(b)
            } else {
                rows.append((y, b.box.height, [b]))
            }
        }
        return rows.map { $0.items.sorted { $0.box.minX < $1.box.minX }.map(\.text).joined(separator: " ") }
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

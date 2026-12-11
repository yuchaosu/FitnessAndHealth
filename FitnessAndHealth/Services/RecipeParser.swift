import Foundation

struct RecipeLine: Identifiable, Equatable {
    let id = UUID()
    var raw: String
    var name: String
    var grams: Double
    var matchedFood: String?
    var nutrition: Nutrition

    static func == (l: RecipeLine, r: RecipeLine) -> Bool { l.id == r.id }
}

/// 离线解析菜谱配料，例如：
/// 鸡胸肉 200g / 两个鸡蛋 / 米饭1碗 / 油 1勺 / 猪肉半斤 / 盐 少许
enum RecipeParser {
    private static let numberPattern = "[0-9]+(?:\\.[0-9]+)?|[零一二两三四五六七八九十半]+"
    private static let unitPattern = "kg|千克|公斤|g|克|ml|毫升|斤|两|个|只|碗|份|根|片|大勺|汤匙|茶匙|小勺|勺|杯|块|盒|袋|包|罐|把|串|瓣|颗|粒|条"
    private static let regex = try! NSRegularExpression(
        pattern: "(\(numberPattern))\\s*(\(unitPattern))?", options: [.caseInsensitive])

    static func parse(_ text: String) -> [RecipeLine] {
        let separators = CharacterSet(charactersIn: "\n,，、;；")
        return text.components(separatedBy: separators)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .compactMap(parseLine)
    }

    static func parseLine(_ line: String) -> RecipeLine? {
        var cleaned = line
        for filler in ["适量", "少许", "少量", "若干", "约", "左右", "大约"] {
            cleaned = cleaned.replacingOccurrences(of: filler, with: "")
        }
        let ns = cleaned as NSString
        var amount: Double?
        var unit: String?
        var name = cleaned

        // 取第一个有效的"数字(+单位)"作为用量
        for m in regex.matches(in: cleaned, range: NSRange(location: 0, length: ns.length)) {
            let numStr = ns.substring(with: m.range(at: 1))
            let unitStr = m.range(at: 2).location != NSNotFound ? ns.substring(with: m.range(at: 2)) : nil
            // 名称本身含中文数字的情况（如"五花肉"、"三文鱼"）不应被当作用量
            if unitStr == nil && Double(numStr) == nil { continue }
            guard let value = parseNumber(numStr) else { continue }
            amount = value
            // 不带单位的小数字（"鸡蛋 2"）按份数理解，大数字（"鸡胸肉 200"）按克
            unit = unitStr?.lowercased() ?? (value <= 10 ? "份" : nil)
            name = ns.replacingCharacters(in: m.range, with: " ")
            break
        }
        name = name.trimmingCharacters(in: CharacterSet.whitespaces.union(.punctuationCharacters))
        guard !name.isEmpty else { return nil }

        let food = FoodDatabase.bestMatch(for: name)
        let grams = toGrams(amount: amount, unit: unit, food: food, hadFiller: cleaned != line)
        let nutrition = food?.nutrition(grams: grams) ?? Nutrition()
        return RecipeLine(raw: line, name: name, grams: grams, matchedFood: food?.name, nutrition: nutrition)
    }

    static func toGrams(amount: Double?, unit: String?, food: FoodItem?, hadFiller: Bool = false) -> Double {
        let serving = food?.servingGrams ?? 100
        guard let amount else {
            // 没写用量：调味品按半份（"适量"），其余按一份
            if food?.servingUnit == "勺" { return hadFiller ? serving / 2 : serving }
            return serving
        }
        switch unit {
        case nil, "g", "克", "ml", "毫升": return amount
        case "kg", "千克", "公斤": return amount * 1000
        case "斤": return amount * 500
        case "两": return amount * 50
        case "汤匙", "大勺": return amount * 15
        case "茶匙", "小勺": return amount * 5
        case "勺": return amount * (food?.servingUnit == "勺" ? serving : 10)
        case "杯": return amount * (food?.servingUnit == "杯" ? serving : 250)
        default: return amount * serving
        }
    }

    static func parseNumber(_ s: String) -> Double? {
        if let d = Double(s) { return d }
        let digits: [Character: Double] = ["零": 0, "一": 1, "二": 2, "两": 2, "三": 3, "四": 4,
                                           "五": 5, "六": 6, "七": 7, "八": 8, "九": 9]
        if s == "半" { return 0.5 }
        var total: Double = 0
        var current: Double = 0
        var sawTen = false
        for ch in s {
            if ch == "十" {
                total += (current == 0 ? 1 : current) * 10
                current = 0
                sawTen = true
            } else if ch == "半" {
                current += 0.5
            } else if let d = digits[ch] {
                current = d
            } else {
                return nil
            }
        }
        let value = total + current
        return value > 0 || sawTen ? value : nil
    }
}

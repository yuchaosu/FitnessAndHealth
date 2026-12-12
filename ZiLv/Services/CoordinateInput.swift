import Foundation

/// 坐标系：GPS 设备与本 App 内部用 WGS-84；国内地图 App 显示 / 复制的坐标多为加偏后的 GCJ-02（高德、腾讯）或 BD-09（百度）
enum CoordinateDatum: String, CaseIterable, Identifiable {
    case wgs84, gcj02, bd09
    var id: String { rawValue }
    var title: String {
        switch self {
        case .wgs84: return "WGS-84"
        case .gcj02: return "GCJ-02"
        case .bd09: return "BD-09"
        }
    }
    var hint: String {
        switch self {
        case .wgs84: return "GPS 设备、手表、两步路 / 六只脚导出的轨迹、Google 地球、国外地图"
        case .gcj02: return "高德、腾讯地图里复制的坐标"
        case .bd09: return "百度地图里复制的坐标"
        }
    }
}

/// 手动输入的坐标解析：支持
/// - 十进制度：`39.9042, 116.4074`、`39.9042 116.4074`、`-33.86,151.21`
/// - 带方向：`39.9042N 116.4074E`、`N39.9042 E116.4074`、`北纬39.9042 东经116.4074`
/// - 度分秒：`39°54'15"N 116°24'27"E`、`39度54分15秒 116度24分27秒`
/// - 度分：`N39 54.25 E116 24.45`、`39°54.25' 116°24.45'`
/// - 高德等"经度,纬度"顺序：第一个数超过 90 时自动交换
enum CoordinateInput {
    struct Parsed: Equatable {
        var lat: Double
        var lon: Double
        /// 输入是"经度在前"，已自动交换
        var swapped = false
    }

    static func parse(_ raw: String) -> Parsed? {
        var t = raw.uppercased()
        let replacements: [(String, String)] = [
            ("，", ","), ("；", ","), (";", ","), ("、", ","), ("：", " "), (":", " "),
            ("º", "°"), ("˚", "°"), ("度", "°"), ("′", "'"), ("’", "'"), ("‘", "'"), ("分", "'"),
            ("″", "\""), ("”", "\""), ("“", "\""), ("''", "\""), ("秒", "\""),
            ("北纬", "N"), ("北緯", "N"), ("南纬", "S"), ("南緯", "S"), ("东经", "E"), ("東經", "E"), ("西经", "W"), ("西經", "W"),
            ("纬度", ""), ("經度", ""), ("经度", ""), ("緯度", ""), ("LAT", ""), ("LNG", ""), ("LON", ""),
        ]
        for (a, b) in replacements { t = t.replacingOccurrences(of: a, with: b) }

        // 按方向字母切成两段（N/S 一段、E/W 一段）
        let hemi = try! NSRegularExpression(pattern: "[NSEW]")
        let ns = t as NSString
        let marks = hemi.matches(in: t, range: NSRange(location: 0, length: ns.length))
        if marks.count == 2 {
            let a = marks[0].range.location, b = marks[1].range.location
            // 方向字母在数字前（N39 E116）还是在数字后（39N 116E）
            let prefix = t.prefix(a).allSatisfy { !$0.isNumber }
            let seg1: String, seg2: String
            if prefix {
                seg1 = ns.substring(with: NSRange(location: a, length: b - a))
                seg2 = ns.substring(from: b)
            } else {
                seg1 = ns.substring(to: a + 1)
                seg2 = ns.substring(with: NSRange(location: a + 1, length: b - a))
            }
            guard let v1 = dms(seg1), let v2 = dms(seg2) else { return nil }
            let h1 = ns.substring(with: marks[0].range), h2 = ns.substring(with: marks[1].range)
            var lat: Double?, lon: Double?
            for (h, v) in [(h1, v1), (h2, v2)] {
                switch h {
                case "N": lat = v
                case "S": lat = -v
                case "E": lon = v
                case "W": lon = -v
                default: break
                }
            }
            guard let lat, let lon else { return nil }
            return valid(Parsed(lat: lat, lon: lon))
        }
        guard marks.isEmpty else { return nil }

        // 没有方向字母：有度分秒符号时按逗号或"度"切两段，否则按数字个数（2 = 度、4 = 度分、6 = 度分秒）
        let numbers = numbersIn(t)
        var v: (Double, Double)?
        if t.contains(",") {
            let parts = t.split(separator: ",", omittingEmptySubsequences: true).map(String.init)
            if parts.count == 2, let a = dms(parts[0]), let b = dms(parts[1]) { v = (a, b) }
        }
        if v == nil {
            switch numbers.count {
            case 2: v = (numbers[0], numbers[1])
            case 4: v = (combine(numbers[0], numbers[1], 0), combine(numbers[2], numbers[3], 0))
            case 6: v = (combine(numbers[0], numbers[1], numbers[2]), combine(numbers[3], numbers[4], numbers[5]))
            default: return nil
            }
        }
        guard let (a, b) = v else { return nil }
        // 经度在前（高德"116.39,39.90"）
        if abs(a) > 90, abs(b) <= 90 { return valid(Parsed(lat: b, lon: a, swapped: true)) }
        return valid(Parsed(lat: a, lon: b))
    }

    /// 一段里的"度 [分 [秒]]"
    private static func dms(_ s: String) -> Double? {
        let n = numbersIn(s)
        guard !n.isEmpty, n.count <= 3 else { return nil }
        let v = combine(n[0], n.count > 1 ? n[1] : 0, n.count > 2 ? n[2] : 0)
        return s.contains("-") && v > 0 ? -v : v
    }

    private static func combine(_ d: Double, _ m: Double, _ s: Double) -> Double {
        guard m >= 0, m < 60, s >= 0, s < 60 else { return .nan }
        let sign: Double = d < 0 ? -1 : 1
        return sign * (abs(d) + m / 60 + s / 3600)
    }

    private static func numbersIn(_ s: String) -> [Double] {
        let re = try! NSRegularExpression(pattern: #"-?\d+(?:\.\d+)?"#)
        let ns = s as NSString
        return re.matches(in: s, range: NSRange(location: 0, length: ns.length)).compactMap { Double(ns.substring(with: $0.range)) }
    }

    private static func valid(_ p: Parsed) -> Parsed? {
        guard p.lat.isFinite, p.lon.isFinite, abs(p.lat) <= 90, abs(p.lon) <= 180 else { return nil }
        return p
    }

    // MARK: 坐标系转换（公开的 GCJ-02 / BD-09 近似算法，误差约 1–2 米）

    /// 转成 WGS-84
    static func toWGS84(lat: Double, lon: Double, from datum: CoordinateDatum) -> (lat: Double, lon: Double) {
        switch datum {
        case .wgs84: return (lat, lon)
        case .gcj02: return gcjToWGS(lat, lon)
        case .bd09:
            let g = bdToGCJ(lat, lon)
            return gcjToWGS(g.lat, g.lon)
        }
    }

    /// 中国境外不加偏
    static func outOfChina(_ lat: Double, _ lon: Double) -> Bool {
        lon < 72.004 || lon > 137.8347 || lat < 0.8293 || lat > 55.8271
    }

    static func wgsToGCJ(_ lat: Double, _ lon: Double) -> (lat: Double, lon: Double) {
        guard !outOfChina(lat, lon) else { return (lat, lon) }
        let a = 6378245.0, ee = 0.00669342162296594323
        var dLat = transformLat(lon - 105, lat - 35)
        var dLon = transformLon(lon - 105, lat - 35)
        let radLat = lat / 180 * .pi
        var magic = sin(radLat)
        magic = 1 - ee * magic * magic
        let sqrtMagic = magic.squareRoot()
        dLat = (dLat * 180) / ((a * (1 - ee)) / (magic * sqrtMagic) * .pi)
        dLon = (dLon * 180) / (a / sqrtMagic * cos(radLat) * .pi)
        return (lat + dLat, lon + dLon)
    }

    /// GCJ-02 → WGS-84：反复迭代逼近（偏移量随位置变化很慢，几次即可收敛到厘米级）
    static func gcjToWGS(_ lat: Double, _ lon: Double) -> (lat: Double, lon: Double) {
        guard !outOfChina(lat, lon) else { return (lat, lon) }
        var w = (lat: lat, lon: lon)
        for _ in 0..<6 {
            let g = wgsToGCJ(w.lat, w.lon)
            w = (w.lat - (g.lat - lat), w.lon - (g.lon - lon))
        }
        return w
    }

    static func bdToGCJ(_ lat: Double, _ lon: Double) -> (lat: Double, lon: Double) {
        let xPi = Double.pi * 3000 / 180
        let x = lon - 0.0065, y = lat - 0.006
        let z = (x * x + y * y).squareRoot() - 0.00002 * sin(y * xPi)
        let theta = atan2(y, x) - 0.000003 * cos(x * xPi)
        return (z * sin(theta), z * cos(theta))
    }

    private static func transformLat(_ x: Double, _ y: Double) -> Double {
        var r = -100 + 2 * x + 3 * y + 0.2 * y * y + 0.1 * x * y + 0.2 * abs(x).squareRoot()
        r += (20 * sin(6 * x * .pi) + 20 * sin(2 * x * .pi)) * 2 / 3
        r += (20 * sin(y * .pi) + 40 * sin(y / 3 * .pi)) * 2 / 3
        r += (160 * sin(y / 12 * .pi) + 320 * sin(y * .pi / 30)) * 2 / 3
        return r
    }

    private static func transformLon(_ x: Double, _ y: Double) -> Double {
        var r = 300 + x + 2 * y + 0.1 * x * x + 0.1 * x * y + 0.1 * abs(x).squareRoot()
        r += (20 * sin(6 * x * .pi) + 20 * sin(2 * x * .pi)) * 2 / 3
        r += (20 * sin(x * .pi) + 40 * sin(x / 3 * .pi)) * 2 / 3
        r += (150 * sin(x / 12 * .pi) + 300 * sin(x / 30 * .pi)) * 2 / 3
        return r
    }
}

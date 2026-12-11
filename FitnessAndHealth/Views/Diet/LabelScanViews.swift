import SwiftUI
import SwiftData
import PhotosUI
import VisionKit

// MARK: - 拍营养成分表

struct NutritionLabelScanView: View {
    var onSave: (CustomFood) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var image: UIImage?
    @State private var pickerItem: PhotosPickerItem?
    @State private var showCamera = false
    @State private var reading: LabelReading?
    @State private var rawLines: [String] = []
    @State private var working = false
    @State private var showForm = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if let image {
                        Image(uiImage: image).resizable().scaledToFit().frame(maxHeight: 240)
                            .frame(maxWidth: .infinity).clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                    HStack {
                        if UIImagePickerController.isSourceTypeAvailable(.camera) {
                            Button { showCamera = true } label: { Label("拍照", systemImage: "camera") }.buttonStyle(.bordered)
                        }
                        PhotosPicker(selection: $pickerItem, matching: .images) { Label("相册", systemImage: "photo") }
                            .buttonStyle(.bordered)
                    }
                } footer: {
                    Text("在本机识别文字，不联网、不使用 AI。正对成分表拍摄，避免反光和弯折。")
                }

                if working { Section { ProgressView("识别中…") } }

                if let r = reading {
                    Section {
                        LabeledContent("标注基准", value: r.basis)
                        LabeledContent("能量", value: "\(Int(r.per100.kcal)) 千卡")
                        LabeledContent("蛋白质", value: String(format: "%.1f g", r.per100.protein))
                        LabeledContent("脂肪", value: String(format: "%.1f g", r.per100.fat))
                        LabeledContent("碳水化合物", value: String(format: "%.1f g", r.per100.carbs))
                        if let s = r.sugar { LabeledContent("糖", value: String(format: "%.1f g", s)) }
                        if let na = r.sodiumMg { LabeledContent("钠", value: "\(Int(na)) mg") }
                    } header: { Text("识别结果（已换算为每 100 g）") }
                    if !r.warnings.isEmpty {
                        Section {
                            ForEach(r.warnings, id: \.self) { Label($0, systemImage: "exclamationmark.triangle").font(.footnote).foregroundStyle(.orange) }
                        }
                    }
                    Section {
                        Button("核对并保存为我的食物") { showForm = true }
                    }
                    Section("识别到的原始文字") {
                        Text(rawLines.joined(separator: "\n")).font(.caption.monospaced()).foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("营养成分表")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } } }
            .fullScreenCover(isPresented: $showCamera) { CameraPicker(image: $image).ignoresSafeArea() }
            .onChange(of: pickerItem) { _, item in
                Task {
                    if let data = try? await item?.loadTransferable(type: Data.self), let ui = UIImage(data: data) { image = ui }
                }
            }
            .onChange(of: image) { _, img in if let img { Task { await recognize(img) } } }
            .sheet(isPresented: $showForm) {
                CustomFoodFormView(prefill: reading) { food in
                    onSave(food)
                    dismiss()
                }
            }
            .errorAlert($error)
        }
    }

    private func recognize(_ img: UIImage) async {
        working = true
        defer { working = false }
        do {
            rawLines = try await TextRecognizer.lines(in: img)
            if rawLines.isEmpty { error = "没有识别到文字，请重新拍摄。"; return }
            reading = NutritionLabelParser.parse(lines: rawLines)
        } catch {
            self.error = error.localizedDescription
        }
    }
}

// MARK: - 成分分析

/// 成品营养成分分析：英国 FSA 红绿灯阈值 + GB 28050 营养声称 + 对照个人目标
struct LabelAnalysisView: View {
    let per100: Per100
    var sugar: Double = -1
    var sodiumMg: Double = -1
    var servingGrams: Double = 100
    var unit: String = "份"
    @Query private var profiles: [UserProfile]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                light("热量", level(per100.kcal, 150, 400), "\(Int(per100.kcal))千卡")
                light("脂肪", level(per100.fat, 3, 17.5), String(format: "%.1fg", per100.fat))
                if sugar >= 0 { light("糖", level(sugar, 5, 22.5), String(format: "%.1fg", sugar)) }
                if sodiumMg >= 0 { light("钠", level(sodiumMg, 120, 600), "\(Int(sodiumMg))mg") }
            }
            Text("每 100 g，绿色=低、黄色=中、红色=高（参考英国 FSA 食品标签标准）")
                .font(.caption2).foregroundStyle(.secondary)

            ForEach(claims, id: \.self) { c in
                Label(c, systemImage: "checkmark.seal").font(.footnote).foregroundStyle(Color.mint1)
            }
            ForEach(cautions, id: \.self) { c in
                Label(c, systemImage: "exclamationmark.triangle").font(.footnote).foregroundStyle(.orange)
            }

            if let p = profiles.first {
                let t = CalorieCalculator.targets(for: p)
                let n = per100.nutrition(grams: servingGrams)
                VStack(alignment: .leading, spacing: 2) {
                    Text("吃 1 \(unit)（\(Int(servingGrams)) g）约 \(Int(n.calories)) 千卡，占你每日目标 \(Comparator.pct(n.calories / max(t.calories, 1)))")
                    Text("蛋白质 \(Comparator.pct(n.protein / max(t.protein, 1))) · 脂肪 \(Comparator.pct(n.fat / max(t.fat, 1))) · 碳水 \(Comparator.pct(n.carbs / max(t.carbs, 1)))")
                        .foregroundStyle(.secondary)
                    if sodiumMg >= 0 {
                        Text("钠 \(Int(sodiumMg * servingGrams / 100)) mg，占每日建议上限（2000 mg）\(Comparator.pct(sodiumMg * servingGrams / 100 / 2000))")
                            .foregroundStyle(.secondary)
                    }
                }
                .font(.footnote)
            }
        }
    }

    private var proteinEnergyShare: Double { per100.kcal > 0 ? per100.protein * 4 / per100.kcal : 0 }

    private var claims: [String] {
        var out: [String] = []
        if per100.protein >= 12 { out.append("高蛋白（≥12 g/100 g）") }
        else if per100.protein >= 6 { out.append("蛋白质来源（≥6 g/100 g）") }
        if per100.fat <= 3 { out.append("低脂（≤3 g/100 g）") }
        if sugar >= 0 && sugar <= 0.5 { out.append("无糖（≤0.5 g/100 g）") }
        else if sugar >= 0 && sugar <= 5 { out.append("低糖（≤5 g/100 g）") }
        if sodiumMg >= 0 && sodiumMg <= 120 { out.append("低钠（≤120 mg/100 g）") }
        if proteinEnergyShare >= 0.3 { out.append("蛋白质供能 \(Comparator.pct(proteinEnergyShare))，适合减脂/增肌期") }
        return out
    }

    private var cautions: [String] {
        var out: [String] = []
        if per100.kcal > 400 { out.append("能量密度高，注意控制份量") }
        if per100.fat > 17.5 { out.append("高脂肪") }
        if sugar > 22.5 { out.append("高糖") }
        if sodiumMg > 600 { out.append("高钠，一天别超过 2000 mg") }
        if per100.kcal > 0 && per100.fat * 9 / per100.kcal > 0.5 { out.append("脂肪供能超过一半") }
        return out
    }

    private func level(_ v: Double, _ low: Double, _ high: Double) -> Color {
        v <= low ? .mint1 : (v > high ? .red : .yellow)
    }

    private func light(_ title: String, _ c: Color, _ v: String) -> some View {
        VStack(spacing: 2) {
            Text(title).font(.caption2.bold())
            Text(v).font(.caption2.monospacedDigit())
        }
        .padding(.vertical, 6).frame(maxWidth: .infinity)
        .background(c.opacity(0.25), in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(c, lineWidth: 1))
    }
}

// MARK: - 扫条码

struct BarcodeLookupView: View {
    var onSave: (CustomFood) -> Void
    @Environment(\.dismiss) private var dismiss
    @Query private var customFoods: [CustomFood]
    @State private var code = ""
    @State private var reading: LabelReading?
    @State private var loading = false
    @State private var showForm = false
    @State private var error: String?

    private var scannerAvailable: Bool { DataScannerViewController.isSupported && DataScannerViewController.isAvailable }

    var body: some View {
        NavigationStack {
            Form {
                if scannerAvailable && reading == nil {
                    Section {
                        BarcodeScanner { scanned in
                            if code != scanned { code = scanned; Task { await lookup() } }
                        }
                        .frame(height: 220)
                        .listRowInsets(EdgeInsets())
                    } footer: { Text("把商品条码放进取景框") }
                }
                Section {
                    TextField("条码数字", text: $code).keyboardType(.numberPad)
                    Button { Task { await lookup() } } label: {
                        if loading { ProgressView() } else { Text("查询") }
                    }
                    .disabled(code.count < 8 || loading)
                } footer: {
                    Text("在 Open Food Facts 公共数据库查询，只发送条码号。国产商品收录不全，查不到时请拍营养成分表。")
                }
                if let r = reading {
                    Section("\(r.brand) \(r.name)") {
                        LabeledContent("能量", value: "\(Int(r.per100.kcal)) 千卡/100g")
                        LabeledContent("蛋白 / 脂肪 / 碳水", value: String(format: "%.1f / %.1f / %.1f g", r.per100.protein, r.per100.fat, r.per100.carbs))
                        ForEach(r.warnings, id: \.self) { Text($0).font(.footnote).foregroundStyle(.orange) }
                        Button("核对并保存为我的食物") { showForm = true }
                    }
                }
            }
            .navigationTitle("扫条码")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } } }
            .sheet(isPresented: $showForm) {
                CustomFoodFormView(prefill: reading) { food in onSave(food); dismiss() }
            }
            .errorAlert($error)
        }
    }

    private func lookup() async {
        let digits = code.filter(\.isNumber)
        // 已保存过的商品直接用本地数据
        if let saved = customFoods.first(where: { $0.barcode == digits && !digits.isEmpty }) {
            onSave(saved); dismiss(); return
        }
        loading = true
        defer { loading = false }
        do { reading = try await OpenFoodFacts.lookup(digits) }
        catch { self.error = error.localizedDescription }
    }
}

/// VisionKit 实时条码扫描（需要真机，模拟器不支持）
struct BarcodeScanner: UIViewControllerRepresentable {
    var onScan: (String) -> Void

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let vc = DataScannerViewController(recognizedDataTypes: [.barcode(symbologies: [.ean13, .ean8, .upce, .code128])],
                                           qualityLevel: .balanced, isHighlightingEnabled: true)
        vc.delegate = context.coordinator
        try? vc.startScanning()
        return vc
    }

    func updateUIViewController(_ vc: DataScannerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(onScan: onScan) }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        let onScan: (String) -> Void
        init(onScan: @escaping (String) -> Void) { self.onScan = onScan }

        func dataScanner(_ scanner: DataScannerViewController, didAdd items: [RecognizedItem], allItems: [RecognizedItem]) {
            for item in items {
                if case .barcode(let b) = item, let v = b.payloadStringValue {
                    onScan(v)
                    return
                }
            }
        }
    }
}

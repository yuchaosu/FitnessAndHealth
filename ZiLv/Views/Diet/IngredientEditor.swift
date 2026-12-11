import SwiftUI
import SwiftData

/// 可编辑的食材清单：每行 = 食材 · 状态 + 数量 + 单位
struct IngredientListEditor: View {
    @Binding var ingredients: [Ingredient]
    var title: String = "食材"
    @State private var showPicker = false

    var body: some View {
        Section {
            ForEach($ingredients) { $item in
                IngredientRow(item: $item)
            }
            .onDelete { ingredients.remove(atOffsets: $0) }
            .onMove { ingredients.move(fromOffsets: $0, toOffset: $1) }
            Button { showPicker = true } label: { Label("添加食材", systemImage: "plus.circle") }
                .sheet(isPresented: $showPicker) {
                    FoodPickerView { ingredients.append($0) }
                }
        } header: {
            HStack {
                Text(title)
                Spacer()
                Text("\(Int(ingredients.totalGrams)) g · \(Int(ingredients.totalNutrition.calories)) 千卡")
            }
        } footer: {
            Text("点状态标签切换生/熟、去皮/带皮、水煮/煎/炒等；左滑删除。克数均为可食部。")
        }
    }
}

struct IngredientRow: View {
    @Binding var item: Ingredient
    @FocusState private var focused: Bool

    private var food: FoodItem? { item.source == .database ? FoodDatabase.named(item.name) : nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                FoodThumbnail(foodName: item.name, size: 32)
                Text(item.name).font(.body)
                if let food, food.hasVariants {
                    Menu {
                        ForEach(food.variants, id: \.label) { v in
                            Button(v.label) { apply(v, of: food) }
                        }
                    } label: {
                        Text(item.variant).font(.caption.bold())
                            .padding(.horizontal, 8).padding(.vertical, 3)
                            .background(Color.brand.opacity(0.15), in: Capsule())
                            .foregroundStyle(Color.brand)
                    }
                } else if !item.variant.isEmpty {
                    Text(item.variant).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Text("\(Int(item.nutrition.calories)) 千卡").font(.subheadline.monospacedDigit())
            }
            HStack(spacing: 8) {
                Button { step(-1) } label: { Image(systemName: "minus.circle") }.buttonStyle(.borderless)
                TextField("数量", value: $item.amount, format: .number)
                    .keyboardType(.decimalPad)
                    .focused($focused)
                    .multilineTextAlignment(.center)
                    .frame(width: 64)
                    .padding(.vertical, 4)
                    .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 6))
                Button { step(1) } label: { Image(systemName: "plus.circle") }.buttonStyle(.borderless)
                Menu {
                    ForEach(units, id: \.self) { u in
                        Button(u == "g" ? "克 (g)" : "\(u)（≈\(item.gramsPerUnit(u).cleanStringOne) g）") { item.switchUnit(to: u) }
                    }
                } label: {
                    HStack(spacing: 2) { Text(item.unit); Image(systemName: "chevron.up.chevron.down").font(.caption2) }
                }
                Spacer()
                if item.unit != "g" {
                    Text("≈\(Int(item.grams)) g").font(.caption).foregroundStyle(.secondary)
                }
            }
            Text("蛋白 \(item.nutrition.protein, specifier: "%.1f") · 碳水 \(item.nutrition.carbs, specifier: "%.1f") · 脂肪 \(item.nutrition.fat, specifier: "%.1f") g")
                .font(.caption2).foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }

    private var units: [String] {
        var list = ["g"]
        let u = food.map { $0.unit(for: $0.variant(item.variant) ?? $0.defaultVariant) } ?? (item.unit == "g" ? nil : item.unit)
        if let u, u != "g" { list.append(u) }
        if item.unit != "g", !list.contains(item.unit) { list.append(item.unit) }
        // 美制单位
        for us in ["oz", "lb"] where !list.contains(us) { list.append(us) }
        if ["杯", "罐", "盒", "瓶"].contains(u ?? ""), !list.contains("fl oz") { list.append("fl oz") }
        return list
    }

    private func step(_ dir: Double) {
        let delta = item.unit == "g" ? (item.amount >= 100 ? 10.0 : 5.0) : 0.5
        item.amount = max(0, item.amount + dir * delta)
    }

    private func apply(_ v: FoodVariant, of food: FoodItem) {
        let grams = item.grams
        item.variant = v.label
        item.per100 = v.per100
        item.unitGrams = food.unitGrams(for: v)
        if item.unit != "g" {
            item.unit = food.unit(for: v)
            // 生熟切换时数量（个数）通常不变，克数按新状态的单位重量变化
        } else {
            item.amount = grams
        }
    }
}

/// 选择食材：内置库 + 自建食物；找不到时可扫成分表、扫条码或手动新建
struct FoodPickerView: View {
    var dismissOnPick = true
    var onPick: (Ingredient) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query(sort: \CustomFood.createdAt, order: .reverse) private var customFoods: [CustomFood]
    @State private var query = ""
    @State private var showLabel = false
    @State private var showBarcode = false
    @State private var showManual = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button { showLabel = true } label: { Label("拍营养成分表（成品）", systemImage: "doc.text.viewfinder") }
                    Button { showBarcode = true } label: { Label("扫条码（Open Food Facts）", systemImage: "barcode.viewfinder") }
                    Button { showManual = true } label: { Label("手动新建食物", systemImage: "square.and.pencil") }
                }
                let customs = customFoods.filter { query.isEmpty || $0.displayName.contains(query) }
                if !customs.isEmpty {
                    Section("我的食物") {
                        ForEach(customs) { c in
                            Button { pick(c.ingredient()) } label: {
                                row(c.displayName, detail: c.variant.isEmpty ? "1\(c.unit) ≈ \(Int(c.unitGrams)) g" : c.variant,
                                    kcal: c.kcal)
                            }
                        }
                        .onDelete { idx in for i in idx { context.delete(customs[i]) } }
                    }
                }
                Section("食物库") {
                    ForEach(FoodDatabase.search(query)) { f in
                        Button { pick(f.ingredient()) } label: {
                            row(f.name, detail: f.hasVariants ? f.variants.map(\.label).joined(separator: " / ")
                                                              : "1\(f.servingUnit) ≈ \(Int(f.servingGrams)) g",
                                kcal: f.kcal)
                        }
                    }
                }
            }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "鸡蛋、鸡腿、米饭…")
            .navigationTitle("选择食材")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } } }
            .sheet(isPresented: $showLabel) { NutritionLabelScanView { pick($0.ingredient()) } }
            .sheet(isPresented: $showBarcode) { BarcodeLookupView { pick($0.ingredient()) } }
            .sheet(isPresented: $showManual) { CustomFoodFormView(initialName: query) { pick($0.ingredient()) } }
        }
    }

    private func row(_ name: String, detail: String, kcal: Double) -> some View {
        HStack {
            FoodThumbnail(foodName: name, size: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(name).foregroundStyle(.primary)
                Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            Text("\(Int(kcal)) 千卡/100g").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
        }
    }

    private func pick(_ i: Ingredient) {
        onPick(i)
        if dismissOnPick { dismiss() }
    }
}

/// 手动新建/编辑自建食物（每 100 g 营养）
struct CustomFoodFormView: View {
    var initialName: String = ""
    var existing: CustomFood?
    var prefill: LabelReading?
    var onSave: (CustomFood) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var name = ""
    @State private var brand = ""
    @State private var variant = ""
    @State private var kcal: Double = 0
    @State private var protein: Double = 0
    @State private var carbs: Double = 0
    @State private var fat: Double = 0
    @State private var sodium: Double = -1
    @State private var sugar: Double = -1
    @State private var unit = "份"
    @State private var unitGrams: Double = 100
    @State private var extras = NutrientExtras()

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("名称（如：鸡胸肉肠）", text: $name)
                    TextField("品牌（可选）", text: $brand)
                    TextField("状态（可选，如：熟、即食）", text: $variant)
                }
                Section {
                    num("热量（千卡）", $kcal)
                    num("蛋白质（g）", $protein)
                    num("碳水（g）", $carbs)
                    num("脂肪（g）", $fat)
                    num("糖（g，可选）", $sugar, optional: true)
                    num("钠（mg，可选）", $sodium, optional: true)
                } header: { Text("每 100 g / 100 mL") } footer: {
                    Text("成分表只有千焦时：千卡 = 千焦 ÷ 4.184。")
                }
                Section {
                    num("饱和脂肪（g）", $extras.saturatedFat, optional: true)
                    num("反式脂肪（g）", $extras.transFat, optional: true)
                    num("胆固醇（mg）", $extras.cholesterolMg, optional: true)
                    num("膳食纤维（g）", $extras.fiber, optional: true)
                    num("添加糖（g）", $extras.addedSugar, optional: true)
                } header: { Text("更多营养素（每 100 g，可选）") } footer: {
                    Text("用于美国 FDA %DV 分析；美国标签按每份标注，请先换算或直接拍照识别。")
                }
                Section("份量") {
                    TextField("单位（如：根、袋、瓶）", text: $unit)
                    num("1 \(unit.isEmpty ? "份" : unit) = 克", $unitGrams)
                }
                if kcal > 0 {
                    Section("成分分析") {
                        LabelAnalysisView(per100: Per100(kcal: kcal, protein: protein, carbs: carbs, fat: fat),
                                          extras: currentExtras, servingGrams: unitGrams, unit: unit)
                    }
                }
            }
            .navigationTitle(existing == nil ? "新建食物" : "编辑食物")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { save() }.disabled(name.isEmpty || kcal < 0)
                }
            }
            .onAppear(perform: load)
        }
    }

    private var currentExtras: NutrientExtras {
        var e = extras
        e.sugar = sugar
        e.sodiumMg = sodium
        return e
    }

    private func num(_ title: String, _ v: Binding<Double>, optional: Bool = false) -> some View {
        LabeledContent(title) {
            TextField(optional ? "未知" : "0",
                      value: Binding(get: { optional && v.wrappedValue < 0 ? nil : v.wrappedValue },
                                     set: { v.wrappedValue = $0 ?? (optional ? -1 : 0) }),
                      format: .number)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
        }
    }

    private func load() {
        if let e = existing {
            name = e.name; brand = e.brand; variant = e.variant; kcal = e.kcal; protein = e.protein
            carbs = e.carbs; fat = e.fat; sodium = e.sodiumMg; sugar = e.sugar; unit = e.unit; unitGrams = e.unitGrams
            extras = e.extras
        } else if let r = prefill {
            name = r.name.isEmpty ? initialName : r.name
            brand = r.brand
            kcal = r.per100.kcal; protein = r.per100.protein; carbs = r.per100.carbs; fat = r.per100.fat
            sodium = r.sodiumMg ?? -1; sugar = r.sugar ?? -1
            extras = r.extras
            if let s = r.servingGrams { unitGrams = s; unit = "份" }
        } else {
            name = initialName
        }
    }

    private func save() {
        let per100 = Per100(kcal: kcal, protein: protein, carbs: carbs, fat: fat)
        let food: CustomFood
        if let e = existing {
            food = e
            e.name = name; e.brand = brand; e.variant = variant; e.kcal = kcal; e.protein = protein
            e.carbs = carbs; e.fat = fat; e.sodiumMg = sodium; e.sugar = sugar; e.unit = unit; e.unitGrams = unitGrams
            e.saturatedFat = extras.saturatedFat; e.transFat = extras.transFat; e.cholesterolMg = extras.cholesterolMg
            e.fiber = extras.fiber; e.addedSugar = extras.addedSugar
        } else {
            food = CustomFood(name: name, variant: variant, brand: brand, barcode: prefill?.barcode ?? "",
                              per100: per100, sodiumMg: sodium, sugar: sugar,
                              unit: unit.isEmpty ? "份" : unit, unitGrams: max(unitGrams, 1),
                              source: prefill?.source ?? .custom)
            food.saturatedFat = extras.saturatedFat; food.transFat = extras.transFat
            food.cholesterolMg = extras.cholesterolMg; food.fiber = extras.fiber; food.addedSugar = extras.addedSugar
            context.insert(food)
        }
        onSave(food)
        dismiss()
    }
}

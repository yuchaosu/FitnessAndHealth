import SwiftUI
import SwiftData

struct FoodSearchView: View {
    @State var meal: MealType
    let date: Date
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var selected: FoodItem?

    var body: some View {
        NavigationStack {
            List(FoodDatabase.search(query)) { item in
                Button { selected = item } label: {
                    HStack {
                        VStack(alignment: .leading) {
                            Text(item.name).foregroundStyle(.primary)
                            Text("1\(item.servingUnit) ≈ \(Int(item.servingGrams)) g").font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text("\(Int(item.kcal)) 千卡/100g").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    }
                }
            }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "米饭、鸡胸肉、拿铁…")
            .overlay {
                if FoodDatabase.search(query).isEmpty {
                    ContentUnavailableView("没找到\"\(query)\"", systemImage: "magnifyingglass",
                                           description: Text("可以试试「拍照识别」或「手动输入」"))
                }
            }
            .navigationTitle("添加\(meal.title)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } } }
            .sheet(item: $selected) { item in
                FoodAmountView(item: item, meal: meal, date: date) { dismiss() }
                    .presentationDetents([.medium])
            }
        }
    }
}

struct FoodAmountView: View {
    let item: FoodItem
    @State var meal: MealType
    let date: Date
    var onSaved: () -> Void
    @Environment(\.modelContext) private var context
    @Environment(HealthKitManager.self) private var health
    @Environment(\.dismiss) private var dismiss
    @State private var useServings = true
    @State private var servings: Double = 1
    @State private var grams: Double = 100

    private var totalGrams: Double { useServings ? servings * item.servingGrams : grams }

    var body: some View {
        let n = item.nutrition(grams: totalGrams)
        NavigationStack {
            Form {
                Picker("餐次", selection: $meal) {
                    ForEach(MealType.allCases) { Text($0.title).tag($0) }
                }
                Picker("单位", selection: $useServings) {
                    Text("按\(item.servingUnit)").tag(true)
                    Text("按克").tag(false)
                }
                .pickerStyle(.segmented)
                if useServings {
                    Stepper(value: $servings, in: 0.5...20, step: 0.5) {
                        LabeledContent("\(servings.cleanString) \(item.servingUnit)", value: "\(Int(totalGrams)) g")
                    }
                } else {
                    Stepper(value: $grams, in: 5...3000, step: 10) {
                        HStack {
                            TextField("克", value: $grams, format: .number).keyboardType(.decimalPad).frame(width: 80)
                            Text("g")
                        }
                    }
                }
                Section {
                    LabeledContent("热量", value: "\(Int(n.calories)) 千卡")
                    NutritionLine(n: n)
                }
            }
            .navigationTitle(item.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        let entry = FoodEntry(date: date, meal: meal, name: item.name, grams: totalGrams,
                                              calories: n.calories, protein: n.protein, carbs: n.carbs, fat: n.fat,
                                              source: .database)
                        RecordStore.addFood(entry, context: context, health: health)
                        dismiss()
                        onSaved()
                    }
                }
            }
        }
    }
}

struct ManualFoodView: View {
    @State var meal: MealType
    let date: Date
    @Environment(\.modelContext) private var context
    @Environment(HealthKitManager.self) private var health
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var grams: Double = 100
    @State private var calories: Double = 0
    @State private var protein: Double = 0
    @State private var carbs: Double = 0
    @State private var fat: Double = 0

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("食物名称", text: $name)
                    Picker("餐次", selection: $meal) {
                        ForEach(MealType.allCases) { Text($0.title).tag($0) }
                    }
                }
                Section {
                    numberRow("重量（g）", $grams)
                    numberRow("热量（千卡）", $calories)
                    numberRow("蛋白质（g）", $protein)
                    numberRow("碳水（g）", $carbs)
                    numberRow("脂肪（g）", $fat)
                } footer: {
                    Text("可参照包装上的营养成分表；注意 1 千卡 = 4.184 千焦。")
                }
            }
            .navigationTitle("手动输入")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        let entry = FoodEntry(date: date, meal: meal, name: name, grams: grams, calories: calories,
                                              protein: protein, carbs: carbs, fat: fat, source: .manual)
                        RecordStore.addFood(entry, context: context, health: health)
                        dismiss()
                    }
                    .disabled(name.isEmpty || calories <= 0)
                }
            }
        }
    }

    private func numberRow(_ title: String, _ value: Binding<Double>) -> some View {
        LabeledContent(title) {
            TextField("0", value: value, format: .number)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
        }
    }
}

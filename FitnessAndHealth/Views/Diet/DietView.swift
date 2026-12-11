import SwiftUI
import SwiftData

enum AddFoodMode: String, Identifiable {
    case search, photo, recipe, manual
    var id: String { rawValue }
}

struct DietView: View {
    @Bindable var profile: UserProfile
    @Environment(\.modelContext) private var context
    @Environment(HealthKitManager.self) private var health
    @Query(sort: \FoodEntry.date) private var foods: [FoodEntry]
    @State private var date = Date.now
    @State private var mode: AddFoodMode?
    @State private var meal = MealType.suggested()

    private var dayFoods: [FoodEntry] { foods.filter { Calendar.current.isDate($0.date, inSameDayAs: date) } }

    var body: some View {
        let total = dayFoods.reduce(Nutrition()) {
            $0 + Nutrition(calories: $1.calories, protein: $1.protein, carbs: $1.carbs, fat: $1.fat)
        }
        let target = CalorieCalculator.targets(for: profile).calories

        NavigationStack {
            List {
                Section {
                    DaySwitcher(date: $date).listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(alignment: .firstTextBaseline) {
                            Text("\(Int(total.calories))").font(.title.bold().monospacedDigit())
                            Text("/ \(Int(target)) 千卡").foregroundStyle(.secondary)
                        }
                        ProgressView(value: min(total.calories, target), total: max(target, 1)).tint(.mint1)
                        NutritionLine(n: total)
                    }
                }
                ForEach(MealType.allCases) { m in
                    let items = dayFoods.filter { $0.meal == m }
                    Section {
                        ForEach(items) { entry in
                            NavigationLink {
                                FoodEntryEditView(entry: entry)
                            } label: {
                                FoodEntryRow(entry: entry)
                            }
                        }
                        .onDelete { idx in
                            for i in idx { RecordStore.deleteFood(items[i], context: context, health: health) }
                        }
                        Menu {
                            addButtons(for: m)
                        } label: {
                            Label("添加\(m.title)", systemImage: "plus.circle").font(.subheadline)
                        }
                    } header: {
                        HStack {
                            Label(m.title, systemImage: m.symbol)
                            Spacer()
                            if !items.isEmpty { Text("\(Int(items.reduce(0) { $0 + $1.calories })) 千卡") }
                        }
                    }
                }
            }
            .navigationTitle("饮食")
            .toolbar {
                Menu {
                    addButtons(for: MealType.suggested())
                } label: {
                    Image(systemName: "plus")
                }
            }
            .sheet(item: $mode) { mode in
                let logDate = date.withCurrentTime()
                switch mode {
                case .search: FoodSearchView(meal: meal, date: logDate)
                case .photo: PhotoFoodView(meal: meal, date: logDate)
                case .recipe: RecipeEstimateView(meal: meal, date: logDate)
                case .manual: ManualFoodView(meal: meal, date: logDate)
                }
            }
        }
    }

    @ViewBuilder
    private func addButtons(for m: MealType) -> some View {
        Button { meal = m; mode = .search } label: { Label("搜索食物库", systemImage: "magnifyingglass") }
        Button { meal = m; mode = .photo } label: { Label("拍照识别", systemImage: "camera") }
        Button { meal = m; mode = .recipe } label: { Label("菜谱 / 配料估算", systemImage: "list.bullet.clipboard") }
        Button { meal = m; mode = .manual } label: { Label("手动输入", systemImage: "square.and.pencil") }
    }
}

struct FoodEntryRow: View {
    let entry: FoodEntry
    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.name)
                Text("\(Int(entry.grams)) g · \(entry.source.title)").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Text("\(Int(entry.calories)) 千卡").monospacedDigit()
        }
    }
}

struct FoodEntryEditView: View {
    @Bindable var entry: FoodEntry

    var body: some View {
        Form {
            Section {
                TextField("名称", text: $entry.name)
                Picker("餐次", selection: Binding(get: { entry.meal }, set: { entry.meal = $0 })) {
                    ForEach(MealType.allCases) { Text($0.title).tag($0) }
                }
                DatePicker("时间", selection: $entry.date)
            }
            Section {
                Stepper(value: Binding(get: { entry.grams }, set: { scale(to: $0) }), in: 1...5000, step: 10) {
                    LabeledContent("重量", value: "\(Int(entry.grams)) g")
                }
            } footer: {
                Text("调整重量会按比例换算热量和营养素。")
            }
            Section("营养") {
                LabeledContent("热量", value: "\(Int(entry.calories)) 千卡")
                LabeledContent("蛋白质", value: String(format: "%.1f g", entry.protein))
                LabeledContent("碳水", value: String(format: "%.1f g", entry.carbs))
                LabeledContent("脂肪", value: String(format: "%.1f g", entry.fat))
            }
            if !entry.note.isEmpty {
                Section("备注") { Text(entry.note).font(.footnote) }
            }
        }
        .navigationTitle("编辑")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func scale(to grams: Double) {
        guard entry.grams > 0 else { entry.grams = grams; return }
        let k = grams / entry.grams
        entry.grams = grams
        entry.calories *= k; entry.protein *= k; entry.carbs *= k; entry.fat *= k
    }
}

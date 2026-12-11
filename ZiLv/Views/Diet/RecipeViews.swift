import SwiftUI
import SwiftData

/// 自制菜谱入口：选已有菜谱（自动带出上次的食材）或新建
struct RecipeListView: View {
    @State var meal: MealType
    let date: Date
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query(sort: \Recipe.updatedAt, order: .reverse) private var recipes: [Recipe]
    @State private var query = ""

    var body: some View {
        NavigationStack {
            List {
                Section {
                    NavigationLink {
                        BatchEditorView(mode: .newRecipe, meal: meal, date: date) { dismiss() }
                    } label: {
                        Label("新建菜谱", systemImage: "plus.circle.fill").foregroundStyle(Color.brand)
                    }
                }
                let list = recipes.filter { query.isEmpty || $0.name.contains(query) }
                if !list.isEmpty {
                    Section("我的菜谱") {
                        ForEach(list) { r in
                            // 点菜谱直接进入「这次做饭」：各食材克重带出上次的，按这次实际用量改
                            NavigationLink {
                                BatchEditorView(mode: .newBatch(r), meal: meal, date: date) { dismiss() }
                            } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(r.name)
                                    Text(r.ingredients.map(\.displayName).joined(separator: "、"))
                                        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                    if let b = r.sortedBatches.first, b.portionsLeft > 0 {
                                        Text("上一锅还剩 \(b.portionsLeft.cleanString) 份")
                                            .font(.caption2).foregroundStyle(Color.brand)
                                    }
                                }
                            }
                        }
                        .onDelete { idx in for i in idx { context.delete(list[i]) } }
                    }
                }
            }
            .searchable(text: $query, prompt: "搜索菜谱")
            .navigationTitle("自制菜谱")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } } }
        }
    }
}

struct RecipeDetailView: View {
    @Bindable var recipe: Recipe
    @State var meal: MealType
    let date: Date
    var onDone: () -> Void
    @Environment(\.modelContext) private var context
    @State private var eatingBatch: RecipeBatch?

    var body: some View {
        List {
            Section {
                NavigationLink {
                    BatchEditorView(mode: .newBatch(recipe), meal: meal, date: date, onDone: onDone)
                } label: {
                    Label("新做一锅（带出上次的食材）", systemImage: "frying.pan")
                }
            } footer: {
                Text("每次做饭的克数可能不同：新做一锅时调整克数即可，菜谱会更新为这次的用量，之前的每一锅都保留。")
            }

            Section("做过的每一锅") {
                ForEach(recipe.sortedBatches) { b in
                    Button { eatingBatch = b } label: { BatchRow(batch: b) }
                        .swipeActions {
                            Button(role: .destructive) { context.delete(b) } label: { Label("删除", systemImage: "trash") }
                            NavigationLink {
                                BatchEditorView(mode: .editBatch(b), meal: meal, date: date) {}
                            } label: { Label("修改", systemImage: "pencil") }
                            .tint(.orange)
                        }
                }
            }

            Section("当前菜谱用量（最近一次）") {
                ForEach(recipe.ingredients) { i in
                    HStack {
                        Text(i.displayName)
                        Spacer()
                        Text(i.amountText).foregroundStyle(.secondary)
                    }
                    .font(.subheadline)
                }
            }
        }
        .navigationTitle(recipe.name)
        .sheet(item: $eatingBatch) { b in
            EatFromBatchView(batch: b, meal: meal, date: date) { onDone() }
                .presentationDetents([.medium, .large])
        }
    }
}

struct BatchRow: View {
    let batch: RecipeBatch
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(batch.cookedAt.formatted(.dateTime.month().day().hour().minute().locale(.zhCN)))
                Spacer()
                Text("每份 \(Int(batch.perServing.calories)) 千卡").monospacedDigit()
            }
            .foregroundStyle(.primary)
            HStack {
                Text("共 \(batch.servings.cleanString) 份 · 已吃 \(batch.portionsEaten.cleanString) 份")
                if batch.portionsLeft > 0 {
                    Text("剩 \(batch.portionsLeft.cleanString) 份").foregroundStyle(Color.brand)
                }
            }
            .font(.caption).foregroundStyle(.secondary)
            Text(batch.ingredients.map { "\($0.displayName) \($0.amountText)" }.joined(separator: "、"))
                .font(.caption2).foregroundStyle(.secondary).lineLimit(2)
        }
    }
}

/// 新建菜谱 / 新做一锅 / 修改某一锅
struct BatchEditorView: View {
    enum Mode {
        case newRecipe
        case newBatch(Recipe)
        case editBatch(RecipeBatch)
    }

    let mode: Mode
    @State var meal: MealType
    let date: Date
    var onDone: () -> Void
    @Environment(\.modelContext) private var context
    @Environment(HealthKitManager.self) private var health
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var ingredients: [Ingredient] = []
    @State private var servings: Double = 2
    @State private var cookedWeight: Double = 0
    @State private var eatNow: Double = 1
    @State private var loaded = false
    @State private var eatingLeftover: RecipeBatch?

    private var isEdit: Bool { if case .editBatch = mode { return true } else { return false } }

    var body: some View {
        let total = ingredients.totalNutrition
        Form {
            if case .newRecipe = mode {
                Section { TextField("菜名（如：番茄牛腩）", text: $name) }
            }
            if case .newBatch(let r) = mode {
                Section {
                    if let last = r.sortedBatches.first, last.portionsLeft > 0 {
                        Button { eatingLeftover = last } label: {
                            Label("吃上一锅剩下的（还剩 \(last.portionsLeft.cleanString) 份）", systemImage: "takeoutbag.and.cup.and.straw")
                        }
                    }
                    NavigationLink {
                        RecipeDetailView(recipe: r, meal: meal, date: date, onDone: onDone)
                    } label: {
                        Label("做过的每一锅（\(r.batches.count)）", systemImage: "clock.arrow.circlepath")
                    }
                } footer: {
                    Text("下面是这次做饭的食材，克重带出上次的用量；按这次实际用量改，保存后菜谱更新为这次的用量。")
                }
            }
            IngredientListEditor(ingredients: $ingredients, title: isEdit ? "这一锅的食材" : "这次做饭的食材")
            Section {
                Stepper("整锅 \(servings.cleanString) 份", value: $servings, in: 1...30, step: 1)
                LabeledContent("熟重（可选，克）") {
                    TextField("没称可不填", value: Binding(get: { cookedWeight > 0 ? cookedWeight : nil },
                                                       set: { cookedWeight = $0 ?? 0 }), format: .number)
                        .keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                }
            } footer: {
                Text("称了熟重之后，吃的时候可以按克记录，比按\"份\"更准。")
            }
            Section("营养") {
                LabeledContent("整锅", value: "\(Int(total.calories)) 千卡")
                LabeledContent("每份", value: "\(Int(total.calories / max(servings, 1))) 千卡")
                NutritionLine(n: total.scaled(1 / max(servings, 1)))
            }
            Section("每份营养素") {
                GlycemicRows(ingredients: ingredients.map { $0.scaled(1 / max(servings, 1)) })
                MicroNutrientRows(micros: ingredients.totalMicros.scaled(1 / max(servings, 1)))
            }
            if !isEdit {
                Section {
                    Stepper(eatNow == 0 ? "这次先不吃（只保存）" : "这顿吃 \(eatNow.cleanString) 份", value: $eatNow, in: 0...servings, step: 0.5)
                    if eatNow > 0 {
                        Picker("餐次", selection: $meal) {
                            ForEach(MealType.allCases) { Text($0.title).tag($0) }
                        }
                    }
                }
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Button("保存") { save() }
                .disabled(ingredients.isEmpty || (isNew && name.trimmingCharacters(in: .whitespaces).isEmpty))
        }
        .onAppear(perform: load)
        .sheet(item: $eatingLeftover) { b in
            EatFromBatchView(batch: b, meal: meal, date: date) { onDone() }
                .presentationDetents([.medium, .large])
        }
    }

    private var isNew: Bool { if case .newRecipe = mode { return true } else { return false } }

    private var title: String {
        switch mode {
        case .newRecipe: return "新建菜谱"
        case .newBatch(let r): return "新做一锅 · \(r.name)"
        case .editBatch: return "修改这一锅"
        }
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        switch mode {
        case .newRecipe: break
        case .newBatch(let r):
            // 食材种类与上次一致，克数沿用上次作为起点，按这次实际情况修改
            ingredients = r.ingredients.map { var i = $0; i.id = UUID(); return i }
            servings = r.servings
        case .editBatch(let b):
            ingredients = b.ingredients
            servings = b.servings
            cookedWeight = b.cookedWeight
        }
    }

    private func save() {
        switch mode {
        case .editBatch(let b):
            b.ingredients = ingredients
            b.servings = servings
            b.cookedWeight = cookedWeight
            // 同步更新已经从这一锅记下的饮食
            for e in b.entries {
                e.ingredients = ingredients.map { $0.scaled(e.portion / max(servings, 0.5)) }
            }
            if let r = b.recipe, r.sortedBatches.first === b {
                r.ingredients = ingredients
                r.servings = servings
            }
            dismiss()
            return
        case .newRecipe, .newBatch:
            let recipe: Recipe
            if case .newBatch(let r) = mode {
                recipe = r
                r.ingredients = ingredients
                r.servings = servings
                r.updatedAt = .now
            } else {
                recipe = Recipe(name: name.trimmingCharacters(in: .whitespaces), ingredients: ingredients, servings: servings)
                context.insert(recipe)
            }
            let batch = RecipeBatch(ingredients: ingredients, servings: servings, cookedWeight: cookedWeight, cookedAt: date)
            context.insert(batch)
            batch.recipe = recipe
            if eatNow > 0 {
                RecipeLogger.eat(batch: batch, portions: eatNow, meal: meal, date: date, context: context, health: health)
            }
            onDone()
        }
    }
}

/// 从已有的一锅里吃一部分（一锅可以分多顿）
struct EatFromBatchView: View {
    let batch: RecipeBatch
    @State var meal: MealType
    let date: Date
    var onDone: () -> Void
    @Environment(\.modelContext) private var context
    @Environment(HealthKitManager.self) private var health
    @Environment(\.dismiss) private var dismiss
    @State private var byWeight = false
    @State private var portions: Double = 1
    @State private var grams: Double = 300

    private var portion: Double {
        byWeight && batch.cookedWeight > 0 ? grams / batch.cookedWeight * batch.servings : portions
    }

    var body: some View {
        let n = batch.total.scaled(portion / max(batch.servings, 0.5))
        NavigationStack {
            Form {
                Section {
                    BatchRow(batch: batch)
                }
                Section {
                    if batch.cookedWeight > 0 {
                        Picker("按", selection: $byWeight) {
                            Text("份").tag(false)
                            Text("克（熟重）").tag(true)
                        }
                        .pickerStyle(.segmented)
                    }
                    if byWeight {
                        Stepper(value: $grams, in: 10...5000, step: 10) {
                            LabeledContent("吃了", value: "\(Int(grams)) g（≈\(portion.cleanStringOne) 份）")
                        }
                    } else {
                        Stepper("吃了 \(portions.cleanString) 份", value: $portions, in: 0.5...max(batch.servings, 0.5), step: 0.5)
                    }
                    Picker("餐次", selection: $meal) {
                        ForEach(MealType.allCases) { Text($0.title).tag($0) }
                    }
                }
                Section {
                    LabeledContent("热量", value: "\(Int(n.calories)) 千卡")
                    NutritionLine(n: n)
                    if portion > batch.portionsLeft + 0.01 {
                        Text("超过这一锅剩余的 \(batch.portionsLeft.cleanString) 份").font(.caption).foregroundStyle(.orange)
                    }
                }
            }
            .navigationTitle("吃这一锅")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("记录") {
                        RecipeLogger.eat(batch: batch, portions: portion, meal: meal, date: date, context: context, health: health)
                        dismiss()
                        onDone()
                    }
                }
            }
            .onAppear { portions = min(1, max(batch.portionsLeft, 0.5)) }
        }
    }
}

@MainActor
enum RecipeLogger {
    static func eat(batch: RecipeBatch, portions: Double, meal: MealType, date: Date,
                    context: ModelContext, health: HealthKitManager) {
        let k = portions / max(batch.servings, 0.5)
        let eaten = batch.ingredients.map { $0.scaled(k) }
        let name = batch.recipe?.name ?? "自制菜"
        let entry = FoodEntry(date: date, meal: meal, name: name, ingredients: eaten, source: .recipe,
                              note: "\(portions.cleanString) / \(batch.servings.cleanString) 份")
        if batch.cookedWeight > 0 { entry.grams = batch.cookedWeight * k }
        entry.portion = portions
        RecordStore.addFood(entry, context: context, health: health)
        entry.batch = batch
    }
}

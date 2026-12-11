import SwiftUI
import SwiftData
import PhotosUI

// MARK: - 拍照识别

struct PhotoFoodView: View {
    @State var meal: MealType
    let date: Date
    @Environment(\.dismiss) private var dismiss
    @State private var image: UIImage?
    @State private var pickerItem: PhotosPickerItem?
    @State private var showCamera = false
    @State private var hint = ""
    @State private var result: AIFoodResult?
    @State private var loading = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if let image {
                        Image(uiImage: image).resizable().scaledToFit()
                            .frame(maxHeight: 260).frame(maxWidth: .infinity)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    HStack {
                        if UIImagePickerController.isSourceTypeAvailable(.camera) {
                            Button { showCamera = true } label: { Label("拍照", systemImage: "camera") }
                                .buttonStyle(.bordered)
                        }
                        PhotosPicker(selection: $pickerItem, matching: .images) {
                            Label("相册", systemImage: "photo")
                        }
                        .buttonStyle(.bordered)
                    }
                    TextField("补充说明（可选），如：半碗饭、少油", text: $hint)
                } footer: {
                    Text("照片会发送给 Claude 进行识别估算，识别结果和记录只保存在本机。拍照时把餐具一起拍进去，估算更准。")
                }

                if image != nil {
                    Section {
                        Button {
                            Task { await analyze() }
                        } label: {
                            HStack {
                                Spacer()
                                if loading { ProgressView().padding(.trailing, 6); Text("识别中…") }
                                else { Label(result == nil ? "开始识别" : "重新识别", systemImage: "sparkles") }
                                Spacer()
                            }
                        }
                        .disabled(loading)
                    }
                }

                if let result {
                    AIResultEditor(result: Binding(get: { result }, set: { self.result = $0 }),
                                   meal: $meal, date: date, source: .photo, combineByDefault: false) { dismiss() }
                }
            }
            .navigationTitle("拍照识别")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } } }
            .fullScreenCover(isPresented: $showCamera) {
                CameraPicker(image: $image).ignoresSafeArea()
            }
            .onChange(of: pickerItem) { _, item in
                Task {
                    if let data = try? await item?.loadTransferable(type: Data.self), let ui = UIImage(data: data) {
                        image = ui
                        result = nil
                    }
                }
            }
            .onChange(of: image) { _, _ in result = nil }
            .errorAlert($error)
        }
    }

    private func analyze() async {
        guard let image else { return }
        loading = true
        defer { loading = false }
        do {
            result = try await FoodAIAnalyzer().analyze(image: image, hint: hint)
        } catch {
            self.error = error.localizedDescription
        }
    }
}

// MARK: - 菜谱估算

struct RecipeEstimateView: View {
    @State var meal: MealType
    let date: Date
    @Environment(\.modelContext) private var context
    @Environment(HealthKitManager.self) private var health
    @Environment(\.dismiss) private var dismiss
    @State private var dishName = ""
    @State private var recipe = ""
    @State private var servings: Double = 1
    @State private var eaten: Double = 1
    @State private var localLines: [RecipeLine] = []
    @State private var aiResult: AIFoodResult?
    @State private var loading = false
    @State private var error: String?

    private var portion: Double { servings > 0 ? eaten / servings : 1 }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("菜名（如：番茄牛腩）", text: $dishName)
                    TextEditor(text: $recipe)
                        .frame(minHeight: 140)
                        .overlay(alignment: .topLeading) {
                            if recipe.isEmpty {
                                Text("每行一种配料，例如：\n牛腩 500g\n番茄 3个\n土豆 1个\n油 2勺\n糖 1勺")
                                    .foregroundStyle(.tertiary).padding(.top, 8).padding(.leading, 4)
                                    .allowsHitTesting(false)
                            }
                        }
                    Stepper("整锅 \(servings.cleanString) 人份", value: $servings, in: 1...20, step: 1)
                    Stepper("我吃了 \(eaten.cleanString) 份", value: $eaten, in: 0.5...20, step: 0.5)
                } footer: {
                    Text("「本地估算」离线匹配内置食物库，「AI 估算」由 Claude 理解整段菜谱（需联网和 API Key）。")
                }

                Section {
                    HStack {
                        Button("本地估算") { localEstimate() }
                            .buttonStyle(.bordered)
                        Spacer()
                        Button {
                            Task { await aiEstimate() }
                        } label: {
                            if loading { ProgressView() } else { Label("AI 估算", systemImage: "sparkles") }
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(loading)
                    }
                    .disabled(recipe.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }

                if !localLines.isEmpty, aiResult == nil {
                    localResultSection
                }

                if let aiResult {
                    AIResultEditor(result: Binding(get: { aiResult }, set: { self.aiResult = $0 }),
                                   meal: $meal, date: date, source: .recipe, combineByDefault: true,
                                   defaultName: dishName) { dismiss() }
                }
            }
            .navigationTitle("菜谱估算")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } } }
            .errorAlert($error)
        }
    }

    @ViewBuilder
    private var localResultSection: some View {
        let total = localLines.reduce(Nutrition()) { $0 + $1.nutrition }
        let mine = total.scaled(portion)
        Section {
            ForEach($localLines) { $line in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(line.name)
                        if let matched = line.matchedFood {
                            Text("匹配：\(matched)").font(.caption).foregroundStyle(.secondary)
                        } else {
                            Text("未匹配到，已按 0 计算，可改用 AI 估算").font(.caption).foregroundStyle(.orange)
                        }
                    }
                    Spacer()
                    TextField("g", value: $line.grams, format: .number)
                        .keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 60)
                        .onChange(of: line.grams) { _, g in
                            if let f = line.matchedFood.flatMap({ name in FoodDatabase.all.first { $0.name == name } }) {
                                line.nutrition = f.nutrition(grams: g)
                            }
                        }
                    Text("g").foregroundStyle(.secondary)
                    Text("\(Int(line.nutrition.calories))").monospacedDigit().frame(width: 44, alignment: .trailing)
                }
            }
        } header: {
            Text("整锅配料（千卡）")
        }
        Section {
            LabeledContent("整锅", value: "\(Int(total.calories)) 千卡")
            LabeledContent("我吃的部分", value: "\(Int(mine.calories)) 千卡")
            NutritionLine(n: mine)
            Picker("餐次", selection: $meal) {
                ForEach(MealType.allCases) { Text($0.title).tag($0) }
            }
            Button("保存为一条记录") {
                let grams = localLines.reduce(0) { $0 + $1.grams } * portion
                let detail = localLines.map { "\($0.name) \(Int($0.grams))g" }.joined(separator: "、")
                let entry = FoodEntry(date: date, meal: meal, name: dishName.isEmpty ? "自制菜" : dishName,
                                      grams: grams, calories: mine.calories, protein: mine.protein,
                                      carbs: mine.carbs, fat: mine.fat, source: .recipe,
                                      note: "配料（整锅 \(servings.cleanString) 份，吃了 \(eaten.cleanString) 份）：\(detail)")
                RecordStore.addFood(entry, context: context, health: health)
                dismiss()
            }
            .disabled(mine.calories <= 0)
        }
    }

    private func localEstimate() {
        aiResult = nil
        localLines = RecipeParser.parse(recipe)
    }

    private func aiEstimate() async {
        loading = true
        defer { loading = false }
        do {
            let text = dishName.isEmpty ? recipe : "菜名：\(dishName)\n\(recipe)"
            aiResult = try await FoodAIAnalyzer().analyze(recipe: text, servings: servings, eatenPortions: eaten)
            if dishName.isEmpty, let name = aiResult?.dishName { dishName = name }
        } catch {
            self.error = error.localizedDescription
        }
    }
}

// MARK: - AI 结果编辑与保存

struct AIResultEditor: View {
    @Binding var result: AIFoodResult
    @Binding var meal: MealType
    let date: Date
    let source: FoodSource
    @State var combineByDefault: Bool
    var defaultName: String = ""
    var onSaved: () -> Void

    @Environment(\.modelContext) private var context
    @Environment(HealthKitManager.self) private var health

    var body: some View {
        Section {
            ForEach($result.items) { $item in
                HStack {
                    TextField("名称", text: $item.name)
                    TextField("g", value: Binding(get: { item.grams }, set: { scale(&item, to: $0) }), format: .number)
                        .keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 56)
                    Text("g").foregroundStyle(.secondary)
                    Text("\(Int(item.calories))").monospacedDigit().frame(width: 44, alignment: .trailing)
                }
            }
            .onDelete { result.items.remove(atOffsets: $0) }
        } header: {
            Text("识别结果（千卡）· 可信度 \(confidenceText)")
        } footer: {
            if !result.notes.isEmpty { Text(result.notes) }
        }

        Section {
            let total = result.total
            LabeledContent("合计", value: "\(Int(total.calories)) 千卡")
            NutritionLine(n: total)
            Picker("餐次", selection: $meal) {
                ForEach(MealType.allCases) { Text($0.title).tag($0) }
            }
            Toggle("合并为一条记录", isOn: $combineByDefault)
            Button("保存") { save() }.disabled(result.items.isEmpty)
        }
    }

    private var confidenceText: String {
        switch result.confidence {
        case "high": return "高"
        case "medium": return "中"
        default: return "低"
        }
    }

    private func scale(_ item: inout AIFoodItem, to grams: Double) {
        guard item.grams > 0, grams > 0 else { item.grams = grams; return }
        let k = grams / item.grams
        item.grams = grams
        item.calories *= k; item.protein *= k; item.carbs *= k; item.fat *= k
    }

    private func save() {
        if combineByDefault {
            let t = result.total
            let name = !defaultName.isEmpty ? defaultName : (result.dishName.isEmpty ? "一餐" : result.dishName)
            let detail = result.items.map { "\($0.name) \(Int($0.grams))g" }.joined(separator: "、")
            let entry = FoodEntry(date: date, meal: meal, name: name,
                                  grams: result.items.reduce(0) { $0 + $1.grams },
                                  calories: t.calories, protein: t.protein, carbs: t.carbs, fat: t.fat,
                                  source: source, note: "\(detail)\n\(result.notes)")
            RecordStore.addFood(entry, context: context, health: health)
        } else {
            for item in result.items {
                let entry = FoodEntry(date: date, meal: meal, name: item.name, grams: item.grams,
                                      calories: item.calories, protein: item.protein, carbs: item.carbs,
                                      fat: item.fat, source: source, note: result.notes)
                RecordStore.addFood(entry, context: context, health: health)
            }
        }
        onSaved()
    }
}

// MARK: - 相机

struct CameraPicker: UIViewControllerRepresentable {
    @Binding var image: UIImage?
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraPicker
        init(_ parent: CameraPicker) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            parent.image = info[.originalImage] as? UIImage
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }
    }
}

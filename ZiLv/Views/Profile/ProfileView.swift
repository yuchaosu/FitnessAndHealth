import SwiftUI
import SwiftData
import Charts

struct ProfileView: View {
    @Bindable var profile: UserProfile
    @Environment(\.modelContext) private var context
    @Environment(HealthKitManager.self) private var health
    @Query(sort: \WeightRecord.date) private var weights: [WeightRecord]
    @State private var syncing = false
    @State private var syncResult: String?
    @State private var lastSync = UserDefaults.standard.object(forKey: HealthAutoSync.lastSyncKey) as? Date
    @State private var showEdit = false
    @State private var showWeight = false
    @AppStorage("exercise_goal_kcal") private var exerciseGoal: Double = 300
    @AppStorage(NutritionStandard.storageKey) private var standardRaw = NutritionStandard.both.rawValue

    var body: some View {
        let body = profile.body
        let targets = CalorieCalculator.targets(for: profile)
        NavigationStack {
            List {
                Section {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(profile.name).font(.title2.bold())
                            Text("\(profile.sex.title) · \(profile.age) 岁 · \(Int(profile.heightCm)) cm · \(profile.weightKg.cleanString) kg")
                                .font(.subheadline).foregroundStyle(.secondary)
                            Label(profile.goal.title, systemImage: profile.goal.symbol)
                                .font(.caption).foregroundStyle(Color.brand)
                        }
                        Spacer()
                        Button("编辑") { showEdit = true }
                    }
                }

                Section {
                    LabeledContent("BMI", value: String(format: "%.1f（%@）", body.bmi, body.bmiCategory))
                    LabeledContent("基础代谢 BMR", value: "\(Int(CalorieCalculator.bmr(body))) 千卡/天")
                    if let katch = CalorieCalculator.bmrKatchMcArdle(weightKg: profile.weightKg, bodyFatPercent: profile.bodyFatPercent) {
                        LabeledContent("按体脂率（Katch-McArdle）", value: "\(Int(katch)) 千卡/天")
                        LabeledContent("体脂率", value: String(format: "%.1f%%", profile.bodyFatPercent))
                    }
                    LabeledContent("日常消耗（不含运动）", value: "\(Int(CalorieCalculator.dailyBaseline(body, activity: profile.activity))) 千卡/天")
                    VStack(alignment: .leading, spacing: 4) {
                        LabeledContent("每日摄入目标", value: "\(Int(targets.calories)) 千卡")
                        Text(CalorieCalculator.explanation(for: profile))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    LabeledContent("蛋白 / 碳水 / 脂肪", value: "\(Int(targets.protein)) / \(Int(targets.carbs)) / \(Int(targets.fat)) g")
                    NumberField(title: "每日运动目标", value: $exerciseGoal, unit: "千卡", range: 50...3000)
                } header: {
                    Text("身体指标")
                }

                Section {
                    if weights.count >= 2 {
                        Chart(weights) { w in
                            LineMark(x: .value("日期", w.date), y: .value("体重", w.weightKg))
                                .interpolationMethod(.catmullRom)
                            PointMark(x: .value("日期", w.date), y: .value("体重", w.weightKg))
                                .symbolSize(20)
                        }
                        .chartYScale(domain: .automatic(includesZero: false))
                        .foregroundStyle(Color.brand)
                        .frame(height: 180)
                        RuleMarkLegend(target: profile.targetWeightKg)
                    }
                    let fats = weights.filter { $0.bodyFatPercent > 0 }
                    if fats.count >= 2 {
                        Text("体脂率（%）").font(.caption).foregroundStyle(.secondary)
                        Chart(fats) { w in
                            LineMark(x: .value("日期", w.date), y: .value("体脂率", w.bodyFatPercent))
                                .interpolationMethod(.catmullRom)
                            PointMark(x: .value("日期", w.date), y: .value("体脂率", w.bodyFatPercent))
                                .symbolSize(20)
                        }
                        .chartYScale(domain: .automatic(includesZero: false))
                        .foregroundStyle(Color.orange)
                        .frame(height: 140)
                    }
                    ForEach(weights.reversed().prefix(10)) { w in
                        LabeledContent {
                            Text("\(w.weightKg.cleanString) kg" + (w.bodyFatPercent > 0 ? String(format: " · 体脂 %.1f%%", w.bodyFatPercent) : ""))
                        } label: {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(w.date.formatted(date: .abbreviated, time: .omitted))
                                if !w.sourceName.isEmpty { Text(w.sourceName).font(.caption2).foregroundStyle(.secondary) }
                            }
                        }
                    }
                    .onDelete { idx in
                        let recent = Array(weights.reversed().prefix(10))
                        for i in idx { RecordStore.deleteWeight(recent[i], context: context, health: health) }
                    }
                    Button { showWeight = true } label: { Label("记录体重", systemImage: "plus") }
                } header: {
                    Text("体重")
                }

                Section {
                    Toggle("与\"健康\"自动同步", isOn: Binding(get: { health.autoSync }, set: { on in
                        health.autoSync = on
                        if on { Task { await HealthAutoSync.run(context: context, profile: profile, health: health) } }
                    }))
                    Button {
                        Task {
                            syncing = true
                            await health.requestAuthorization()
                            let r = await HealthAutoSync.run(context: context, profile: profile, health: health, manual: true)
                            syncing = false
                            syncResult = r?.summary ?? "同步没有完成，请检查「健康」权限"
                            lastSync = UserDefaults.standard.object(forKey: HealthAutoSync.lastSyncKey) as? Date
                        }
                    } label: {
                        HStack {
                            Text("立即同步")
                            Spacer()
                            if syncing { ProgressView() }
                            else if let lastSync {
                                Text(lastSync.formatted(.relative(presentation: .named))).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                    .disabled(syncing)
                    if let syncResult { Text(syncResult).font(.footnote).foregroundStyle(.secondary) }
                    Button("授权 / 检查\"健康\"权限") { Task { await health.requestAuthorization() } }
                } header: {
                    Text("Apple 健康")
                } footer: {
                    Text("写入：体能训练、活动能量、饮食热量与三大营养素、体重。读取：步数、活动能量、心率、身高体重、体脂率、其他设备的体能训练。如需修改权限，请到「设置 → 健康 → 数据访问与设备」。")
                }

                Section {
                    Picker("饮食分析标准", selection: $standardRaw) {
                        ForEach(NutritionStandard.allCases) { Text($0.title).tag($0.rawValue) }
                    }
                } footer: {
                    Text("中国：GB 28050 营养标签、中国居民膳食指南；美国：FDA 营养标签 %DV 与营养声称、美国膳食指南（DGA）。影响成品成分分析和日历中的饮食建议。")
                }

                Section {
                    NavigationLink { RingPaletteView() } label: {
                        LabeledContent("日历圆环配色", value: RingPalette.current.title)
                    }
                }

                Section {
                    NavigationLink("AI 设置") { AISettingsView() }
                    NavigationLink("图片来源与许可") { ImageCreditsView() }
                } footer: {
                    Text("数据只保存在本机。")
                }
            }
            .navigationTitle("我的")
            .toolbarTitleDisplayMode(.inlineLarge)
            .keyboardDoneButton()
            .sheet(isPresented: $showEdit) { ProfileEditView(profile: profile) }
            .sheet(isPresented: $showWeight) {
                WeightEntryView(initial: profile.weightKg) { kg, date in
                    RecordStore.addWeight(kg, date: date, profile: profile, context: context, health: health)
                }
                .presentationDetents([.medium])
            }
        }
    }
}

private struct RuleMarkLegend: View {
    let target: Double
    var body: some View {
        Text("目标体重 \(target.cleanString) kg").font(.caption).foregroundStyle(.secondary)
    }
}

struct ProfileEditView: View {
    @Bindable var profile: UserProfile
    @Environment(\.dismiss) private var dismiss
    @State private var draft = ProfileDraft()

    var body: some View {
        NavigationStack {
            Form {
                ProfileFormSections(draft: $draft)
                Section {
                    LabeledContent("自定义每日摄入") {
                        TextField("自动", value: $draft.customCalories, format: .number)
                            .keyboardType(.numberPad).multilineTextAlignment(.trailing)
                    }
                } footer: {
                    Text("填 0 表示按目标自动计算。")
                }
            }
            .keyboardDoneButton()
            .navigationTitle("编辑资料")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { draft.apply(to: profile); dismiss() }
                }
            }
            .onAppear { draft = ProfileDraft(profile) }
        }
    }
}

struct WeightEntryView: View {
    @State var initial: Double
    var onSave: (Double, Date) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var date = Date.now
    @FocusState private var weightFocused: Bool

    var body: some View {
        NavigationStack {
            Form {
                DatePicker("时间", selection: $date, in: ...Date.now)
                LabeledContent("体重") {
                    HStack(spacing: 4) {
                        TextField("kg", value: $initial, format: .number.precision(.fractionLength(0...1)))
                            .keyboardType(.decimalPad).font(.title2.monospacedDigit())
                            .multilineTextAlignment(.trailing)
                            .focused($weightFocused)
                            .frame(maxWidth: 120)
                        Text("kg").foregroundStyle(.secondary)
                    }
                }
            }
            .keyboardDoneButton()
            .onAppear { weightFocused = true }
            .navigationTitle("记录体重")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { onSave(min(max(initial, 30), 200), date); dismiss() }
                }
            }
        }
    }
}

struct AISettingsView: View {
    @State private var apiKey = KeychainStore.get(FoodAIAnalyzer.apiKeyAccount) ?? ""
    @AppStorage(FoodAIAnalyzer.modelDefaultsKey) private var model = FoodAIAnalyzer.defaultModel
    @AppStorage(FoodAIAnalyzer.regionDefaultsKey) private var region = KimiRegion.global.rawValue
    @AppStorage(FoodAIAnalyzer.effortKey) private var effort = ReasoningEffort.low.rawValue
    @AppStorage(SuggestionOptimizer.enabledKey) private var optimizeSuggestions = false
    @State private var saved = false
    @State private var checking = false
    @State private var checkResult: String?
    @State private var platformModels = UserDefaults.standard.stringArray(forKey: FoodAIAnalyzer.modelListKey) ?? []
    @State private var fetchingModels = false
    @State private var modelsError: String?

    private var selectedRegion: KimiRegion { KimiRegion(rawValue: region) ?? .global }

    var body: some View {
        Form {
            Section {
                Picker("平台", selection: $region) {
                    ForEach(KimiRegion.allCases) { Text($0.title).tag($0.rawValue) }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            } header: {
                Text("Kimi 开放平台")
            } footer: {
                Text("Key 只能用于创建它的平台。")
            }
            Section {
                SecureField("sk-…", text: $apiKey)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button("保存到钥匙串") {
                    KeychainStore.set(apiKey.trimmingCharacters(in: .whitespacesAndNewlines), for: FoodAIAnalyzer.apiKeyAccount)
                    saved = true
                }
                Button {
                    Task { await verify() }
                } label: {
                    HStack {
                        Text("验证 Key 并自动选择平台")
                        if checking { Spacer(); ProgressView() }
                    }
                }
                .disabled(apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || checking)
                if let checkResult {
                    Text(checkResult).font(.footnote).foregroundStyle(.secondary)
                }
                if !apiKey.isEmpty {
                    Button("删除 Key", role: .destructive) {
                        apiKey = ""
                        KeychainStore.set(nil, for: FoodAIAnalyzer.apiKeyAccount)
                    }
                }
                Link("去创建 API Key", destination: selectedRegion.consoleURL)
            } header: {
                Text("Kimi API Key")
            } footer: {
                Text("照片会发送给 Kimi 识别；Key 只存在本机钥匙串。")
            }
            Section {
                if platformModels.isEmpty {
                    LabeledContent("当前模型", value: model)
                } else {
                    Picker("模型", selection: $model) {
                        ForEach(platformModels, id: \.self) { Text($0).tag($0) }
                    }
                }
                Button {
                    Task { await fetchModels() }
                } label: {
                    HStack {
                        Text(platformModels.isEmpty ? "从平台获取模型列表" : "刷新模型列表")
                        if fetchingModels { Spacer(); ProgressView() }
                    }
                }
                .disabled(apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || fetchingModels)
                if let modelsError { Text(modelsError).font(.footnote).foregroundStyle(.red) }
            } header: {
                Text("模型")
            }
            Section {
                Picker("思考强度", selection: $effort) {
                    ForEach(ReasoningEffort.allCases) { Text($0.title).tag($0.rawValue) }
                }
            } footer: {
                Text("仅 Kimi K3 系列支持。")
            }
            Section("本月用量") {
                let m = KimiUsage.thisMonth()
                LabeledContent("调用次数", value: "\(m.calls)")
                LabeledContent("输入 tokens", value: m.prompt.formatted())
                LabeledContent("输出 tokens", value: m.completion.formatted() + (m.reasoning > 0 ? "（思考 \(m.reasoning.formatted())）" : ""))
                NavigationLink("最近调用") { KimiUsageListView() }
            }
            Section {
                Toggle("用大模型优化建议", isOn: $optimizeSuggestions)
            } footer: {
                Text("开启后，日历的饮食、训练建议下方出现「用 Kimi 优化建议」，点按时发送该时段的统计数据。")
            }
        }
        .navigationTitle("AI 设置")
        .alert("已保存", isPresented: $saved) { Button("好") {} }
    }

    /// 从当前平台获取可用的模型 ID 列表
    private func fetchModels() async {
        fetchingModels = true
        modelsError = nil
        defer { fetchingModels = false }
        do {
            let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
            platformModels = try await KimiClient.listModels(apiKey: key, region: selectedRegion)
            UserDefaults.standard.set(platformModels, forKey: FoodAIAnalyzer.modelListKey)
        } catch {
            modelsError = error.localizedDescription
        }
    }

    /// 验证 Key：自动判断属于国际版还是中国版，验证通过就保存
    private func verify() async {
        let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        checking = true
        defer { checking = false }
        if let r = await FoodAIAnalyzer.detectRegion(apiKey: key) {
            region = r.rawValue
            KeychainStore.set(key, for: FoodAIAnalyzer.apiKeyAccount)
            checkResult = "Key 有效（\(r.title)），已保存。"
            platformModels = UserDefaults.standard.stringArray(forKey: FoodAIAnalyzer.modelListKey) ?? []
        } else {
            checkResult = "验证没有通过，请检查 Key 和网络。"
        }
    }
}

/// 最近的 Kimi 调用明细
struct KimiUsageListView: View {
    @State private var records = KimiUsage.records

    var body: some View {
        List {
            if records.isEmpty {
                Text("还没有调用记录").foregroundStyle(.secondary)
            }
            ForEach(records) { r in
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text(r.feature).font(.subheadline.bold())
                        Spacer()
                        Text(r.date.formatted(date: .abbreviated, time: .shortened)).font(.caption).foregroundStyle(.secondary)
                    }
                    Text("\(r.model)\(r.effort.map { " · 思考 \($0)" } ?? "") · \(String(format: "%.1f", r.seconds)) 秒")
                        .font(.caption).foregroundStyle(.secondary)
                    Text("输入 \(r.promptTokens) · 输出 \(r.completionTokens)（思考 \(r.reasoningTokens)）· 合计 \(r.totalTokens)")
                        .font(.caption.monospacedDigit())
                }
            }
        }
        .navigationTitle("最近调用")
        .toolbar {
            if !records.isEmpty {
                Button("清空", role: .destructive) { KimiUsage.clear(); records = [] }
            }
        }
    }
}

import SwiftUI
import SwiftData

/// 动作库：按部位分类，可按器械筛选；内置动作带写死的要领和注意事项，自建动作可编辑
struct ExerciseLibraryView: View {
    @Bindable var profile: UserProfile
    /// 打开时默认选中的部位（如有氧日添加动作时默认「有氧」）
    var initialPart: BodyPart? = nil
    /// 非 nil 时为"选择动作"模式（训练中添加动作）
    var onPick: ((Exercise) -> Void)? = nil
    @Query(sort: \CustomExercise.createdAt, order: .reverse) private var customs: [CustomExercise]
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var part: BodyPart?
    @State private var equipment: Equipment?
    @State private var showNew = false
    @State private var detail: Exercise?

    var body: some View {
        List {
            Section {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack {
                        chip("全部", selected: part == nil) { part = nil }
                        ForEach(BodyPart.allCases) { p in chip(p.title, selected: part == p) { part = p } }
                    }
                }
                .listRowInsets(EdgeInsets(top: 6, leading: 12, bottom: 6, trailing: 12))
                Picker("器械", selection: $equipment) {
                    Text("全部器械").tag(Equipment?.none)
                    ForEach(Equipment.allCases) { Text($0.title).tag(Equipment?.some($0)) }
                }
            }
            let mine = customs.map(\.asExercise).filter(matches)
            if !mine.isEmpty {
                Section("我的动作") {
                    ForEach(mine) { row($0) }
                        .onDelete { idx in for i in idx { if let c = mine[i].custom { context.delete(c) } } }
                }
            }
            ForEach(BodyPart.allCases) { p in
                let items = ExerciseLibrary.byPart(p).filter(matches)
                if !items.isEmpty {
                    Section("\(p.title)（\(items.count)）") { ForEach(items) { row($0) } }
                }
            }
        }
        .searchable(text: $query, prompt: "搜索动作")
        .onAppear { if part == nil, let initialPart { part = initialPart } }
        .navigationTitle(onPick == nil ? "动作库" : "添加动作")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if onPick != nil {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
            }
            ToolbarItem(placement: .primaryAction) {
                Button { showNew = true } label: { Label("新建动作", systemImage: "plus") }
            }
        }
        .sheet(isPresented: $showNew) { CustomExerciseFormView(existing: nil) }
        .navigationDestination(item: $detail) { e in ExerciseDetailView(exercise: e, profile: profile) }
    }

    private func matches(_ e: Exercise) -> Bool {
        (part == nil || e.bodyPart == part) && (equipment == nil || e.equipment == equipment)
            && (query.isEmpty || e.name.contains(query))
    }

    @ViewBuilder
    private func row(_ e: Exercise) -> some View {
        if let onPick {
            // 选择模式：点整行 = 添加；右侧 ⓘ 单独查看详情（同一行里放两个可点控件时必须用 borderless，否则一次点按会触发全部）
            HStack {
                Button { onPick(e) } label: { label(e).contentShape(Rectangle()) }
                    .buttonStyle(.borderless)
                    .tint(.primary)
                Button { detail = e } label: {
                    Image(systemName: "info.circle").font(.title3)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("查看\(e.name)详情")
            }
        } else {
            NavigationLink { ExerciseDetailView(exercise: e, profile: profile) } label: { label(e) }
        }
    }

    private func label(_ e: Exercise) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text(e.name).foregroundStyle(.primary)
                    if e.isCustom { Image(systemName: "person.fill").font(.caption2).foregroundStyle(Color.brand) }
                }
                let m = e.muscles.prefix(3).map(\.title).joined(separator: "、")
                Text([e.equipment == .none ? nil : e.equipment.title, m.isEmpty ? nil : m].compactMap { $0 }.joined(separator: " · "))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
        }
        .contentShape(Rectangle())
    }

    private func chip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.subheadline)
                .padding(.horizontal, 12).padding(.vertical, 5)
                .background(selected ? Color.brand : Color(.tertiarySystemFill), in: Capsule())
                .foregroundStyle(selected ? .white : .primary)
        }
        .buttonStyle(.plain)
    }
}

struct ExerciseDetailView: View {
    let exercise: Exercise
    @Bindable var profile: UserProfile
    @State private var editing = false
    @State private var logging = false

    var body: some View {
        let guide = ExerciseGuides.guide(for: exercise.name)
        List {
            Section {
                if let guide { Text(guide.summary) }
                LabeledContent("部位", value: exercise.bodyPart.title)
                if exercise.equipment != .none { LabeledContent("器械", value: exercise.equipment.title) }
                LabeledContent("记录方式", value: exercise.recordType.title)
                LabeledContent("强度 MET", value: exercise.met.cleanString)
                LabeledContent("30 分钟约消耗",
                               value: "\(Int(CalorieCalculator.exerciseCalories(met: exercise.met, minutes: 30, body: profile.body))) 千卡")
            }
            if !exercise.muscles.isEmpty {
                Section("目标肌群") {
                    BodyMapView(muscles: Dictionary(uniqueKeysWithValues: exercise.muscles.enumerated().map { ($1, $0 == 0 ? 1.6 : 0.8) }))
                }
            }
            if let guide {
                listSection("动作要领", guide.steps, numbered: true, icon: nil, color: .primary)
                listSection("注意事项", guide.cautions, numbered: false, icon: "exclamationmark.triangle.fill", color: .orange)
                listSection("常见错误", guide.mistakes, numbered: false, icon: "xmark.circle", color: .red)
                if let b = guide.breathing {
                    Section("呼吸") { Text(b) }
                }
            }
            if let c = exercise.custom {
                if !c.steps.isEmpty { Section("动作要领") { Text(c.steps) } }
                if !c.cautions.isEmpty {
                    Section("注意事项") { Label(c.cautions, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange) }
                }
            }
            ExerciseHistoryView(name: exercise.name, recordType: exercise.recordType)
            if !exercise.isStrength {
                Section {
                    Button { logging = true } label: { Label("快速记录这个运动", systemImage: "plus.circle") }
                }
            }
        }
        .navigationTitle(exercise.name)
        .toolbar {
            if exercise.custom != nil { Button("编辑") { editing = true } }
        }
        .sheet(isPresented: $editing) { CustomExerciseFormView(existing: exercise.custom) }
        .sheet(isPresented: $logging) {
            NavigationStack { WorkoutLogView(exercise: exercise, profile: profile) { logging = false } }
        }
    }

    @ViewBuilder
    private func listSection(_ title: String, _ items: [String], numbered: Bool, icon: String?, color: Color) -> some View {
        if !items.isEmpty {
            Section(title) {
                ForEach(Array(items.enumerated()), id: \.offset) { i, t in
                    HStack(alignment: .top, spacing: 8) {
                        if numbered {
                            Text("\(i + 1)").font(.caption.bold()).foregroundStyle(.white)
                                .frame(width: 20, height: 20).background(Color.brand, in: Circle())
                        } else if let icon {
                            Image(systemName: icon).foregroundStyle(color).font(.footnote)
                        }
                        Text(t).font(.subheadline)
                    }
                }
            }
        }
    }
}

struct CustomExerciseFormView: View {
    let existing: CustomExercise?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var name = ""
    @State private var met: Double = 5
    @State private var muscles: [Muscle] = []
    @State private var steps = ""
    @State private var cautions = ""
    @State private var part: BodyPart = .chest
    @State private var equipment: Equipment = .dumbbell
    @State private var recordType: RecordType = .weightReps

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("动作名称", text: $name)
                    Picker("部位", selection: $part) {
                        ForEach(BodyPart.allCases) { Text($0.title).tag($0) }
                    }
                    Picker("器械", selection: $equipment) {
                        ForEach(Equipment.allCases) { Text($0.title).tag($0) }
                    }
                    Picker("记录方式", selection: $recordType) {
                        ForEach(RecordType.allCases) { Text($0.title).tag($0) }
                    }
                    Stepper(value: $met, in: 1...20, step: 0.5) { LabeledContent("强度 MET", value: met.cleanString) }
                } footer: {
                    Text("MET 参考：散步 3、快走 4.3、力量训练 3.5-6、慢跑 7、跑步 10、跳绳 11。")
                }
                Section {
                    ForEach(Muscle.allCases) { m in
                        Button {
                            if let i = muscles.firstIndex(of: m) { muscles.remove(at: i) } else { muscles.append(m) }
                        } label: {
                            HStack {
                                Text(m.title).foregroundStyle(.primary)
                                Spacer()
                                if let i = muscles.firstIndex(of: m) {
                                    Text(i == 0 ? "主要" : "次要").font(.caption).foregroundStyle(Color.brand)
                                }
                            }
                        }
                    }
                } header: { Text("目标肌群") } footer: { Text("第一个选中的为主要肌群。") }
                Section("动作要领") { TextEditor(text: $steps).frame(minHeight: 80) }
                Section("注意事项") { TextEditor(text: $cautions).frame(minHeight: 80) }
            }
            .navigationTitle(existing == nil ? "新建动作" : "编辑动作")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { save() }.disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear {
                guard let e = existing else { return }
                name = e.name; met = e.met; muscles = e.muscles
                steps = e.steps; cautions = e.cautions
                part = e.bodyPart; equipment = e.equipment; recordType = e.recordType
            }
        }
    }

    private func save() {
        let n = name.trimmingCharacters(in: .whitespaces)
        let category: ExerciseCategory = part.isStrength ? .strength
            : ([.cardio: .cardio, .sports: .ball, .flexibility: .flexibility, .daily: .daily] as [BodyPart: ExerciseCategory])[part] ?? .cardio
        let target = existing ?? CustomExercise(name: n, category: category, met: met, muscles: muscles)
        if existing == nil { context.insert(target) }
        target.name = n; target.category = category; target.met = met; target.muscles = muscles
        target.steps = steps; target.cautions = cautions
        target.bodyPart = part; target.equipment = equipment; target.recordType = recordType
        target.usesDistance = recordType == .distanceTime
        dismiss()
    }
}

/// 编辑一条运动记录（仅本地；从"健康"导入的原始记录不会被改动）
struct WorkoutEditView: View {
    @Bindable var record: WorkoutRecord
    @Bindable var profile: UserProfile

    var body: some View {
        Form {
            Section {
                TextField("名称", text: $record.exerciseName)
                DatePicker("开始时间", selection: $record.date, in: ...Date.now)
                Stepper(value: $record.durationMinutes, in: 1...600, step: 1) {
                    LabeledContent("时长", value: "\(Int(record.durationMinutes)) 分钟")
                }
                if record.category == .strength || record.sets > 0 {
                    Stepper("组数：\(record.sets)", value: $record.sets, in: 0...30)
                    Stepper("每组次数：\(record.reps)", value: $record.reps, in: 0...100)
                    Stepper(value: $record.weightKg, in: 0...400, step: 2.5) {
                        LabeledContent("重量", value: record.weightKg > 0 ? "\(record.weightKg.cleanString) kg" : "自重")
                    }
                }
                LabeledContent("距离（km）") {
                    TextField("无", value: $record.distanceKm, format: .number)
                        .keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                }
            }
            Section {
                LabeledContent("消耗（千卡）") {
                    TextField("千卡", value: Binding(get: { record.calories.rounded() },
                                                   set: { record.calories = $0; record.caloriesEdited = true }),
                              format: .number)
                        .keyboardType(.numberPad).multilineTextAlignment(.trailing)
                }
                if record.caloriesEdited {
                    Button("恢复自动计算") { record.caloriesEdited = false; recalc() }
                }
            } footer: {
                Text(record.caloriesEdited ? "已手动修改消耗，调整时长不会再自动重算。"
                                           : "按 MET \(record.met.cleanString) × 你的基础代谢 × 时长自动计算。")
            }
            Section("备注") { TextEditor(text: $record.note).frame(minHeight: 60) }
            if record.importedFromHealth {
                Section { Text("这条记录来自\"健康\"，这里的修改只保存在本 App。").font(.footnote).foregroundStyle(.secondary) }
            }
        }
        .navigationTitle("编辑运动")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: record.durationMinutes) { _, _ in recalc() }
        .onChange(of: record.distanceKm) { _, _ in recalc() }
    }

    private func recalc() {
        guard !record.caloriesEdited else { return }
        if let ex = ExerciseLibrary.named(record.exerciseName), record.distanceKm > 0 {
            record.met = CalorieCalculator.adjustedMET(for: ex, minutes: record.durationMinutes, distanceKm: record.distanceKm)
        }
        record.calories = CalorieCalculator.exerciseCalories(met: record.met, minutes: record.durationMinutes, body: profile.body)
    }
}

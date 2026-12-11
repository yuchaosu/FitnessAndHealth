import SwiftUI
import SwiftData

struct WorkoutListView: View {
    @Bindable var profile: UserProfile
    @Environment(\.modelContext) private var context
    @Environment(HealthKitManager.self) private var health
    @Query(sort: \WorkoutRecord.date, order: .reverse) private var records: [WorkoutRecord]
    @Query(sort: \WorkoutSession.startedAt, order: .reverse) private var sessions: [WorkoutSession]
    @State private var showPicker = false
    @State private var importMessage: String?
    @State private var openSession: WorkoutSession?

    private var activeSession: WorkoutSession? { sessions.first { $0.isActive } }

    private var grouped: [(Date, [WorkoutRecord])] {
        Dictionary(grouping: records) { $0.date.startOfDay }
            .sorted { $0.key > $1.key }
            .map { ($0.key, $0.value) }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if let active = activeSession {
                        Button { openSession = active } label: {
                            HStack {
                                Image(systemName: "timer").font(.title2)
                                VStack(alignment: .leading) {
                                    Text("继续训练：\(active.displayTitle)").font(.headline)
                                    TimelineView(.periodic(from: .now, by: 1)) { _ in
                                        Text("已进行 \(SessionView.clock(active.duration)) · \(active.doneSetCount) 组")
                                            .font(.caption.monospacedDigit())
                                    }
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                            }
                            .foregroundStyle(.white)
                        }
                        .listRowBackground(Color.mint1)
                    } else {
                        Button { startSession() } label: {
                            Label("开始训练", systemImage: "play.fill").font(.headline)
                                .frame(maxWidth: .infinity)
                        }
                        .foregroundStyle(.white)
                        .listRowBackground(Color.mint1)
                    }
                    NavigationLink { ExerciseLibraryView(profile: profile) } label: {
                        Label("动作库", systemImage: "books.vertical")
                    }
                    NavigationLink { BodyPartStatsView(sessions: sessions) } label: {
                        Label("部位训练统计", systemImage: "chart.bar.xaxis")
                    }
                    NavigationLink { BarPathHomeView() } label: {
                        Label("杠铃轨迹分析", systemImage: "point.topleft.down.to.point.bottomright.curvepath")
                    }
                }
                weekSummary
                ForEach(grouped, id: \.0) { day, items in
                    Section {
                        ForEach(items) { r in
                            if let uid = r.sessionUID, let s = sessions.first(where: { $0.uid == uid }) {
                                Button { openSession = s } label: { WorkoutRow(record: r) }
                                    .foregroundStyle(.primary)
                            } else {
                                NavigationLink { WorkoutEditView(record: r, profile: profile) } label: { WorkoutRow(record: r) }
                            }
                        }
                        .onDelete { idx in
                            for i in idx {
                                let r = items[i]
                                if let uid = r.sessionUID, let s = sessions.first(where: { $0.uid == uid }) { context.delete(s) }
                                RecordStore.deleteWorkout(r, context: context, health: health)
                            }
                        }
                    } header: {
                        HStack {
                            Text(day, format: .dateTime.month().day().weekday())
                            Spacer()
                            Text("\(Int(items.reduce(0) { $0 + $1.calories })) 千卡")
                        }
                    }
                }
            }
            .overlay {
                if records.isEmpty {
                    ContentUnavailableView("还没有运动记录", systemImage: "figure.run",
                                           description: Text("点右上角 + 记录，或从\"健康\"导入 Apple Watch 的训练"))
                }
            }
            // 分组列表默认在第一个分区上方留一大段空白；收窄，让内容紧贴标题（与首页、日历一致）
            .contentMargins(.top, 4, for: .scrollContent)
            .navigationTitle("运动")
            .toolbarTitleDisplayMode(.inlineLarge)
            .toolbar {
                // 标题与按钮同一行（inlineLarge），按钮都放在右侧
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button { Task { await importFromHealth() } } label: {
                        Label("从健康导入", systemImage: "square.and.arrow.down")
                    }
                    Button { showPicker = true } label: { Label("快速记录有氧/运动", systemImage: "plus") }
                }
            }
            .sheet(isPresented: $showPicker) {
                ExercisePickerView(profile: profile)
            }
            .fullScreenCover(item: $openSession) { s in SessionView(session: s, profile: profile) }
            .alert("导入结果", isPresented: Binding(get: { importMessage != nil }, set: { if !$0 { importMessage = nil } })) {
                Button("好") {}
            } message: { Text(importMessage ?? "") }
        }
    }

    private func startSession() {
        let s = WorkoutSession()
        context.insert(s)
        openSession = s
    }

    @ViewBuilder
    private var weekSummary: some View {
        let weekStart = Date.now.adding(days: -Weekday.index(of: .now)).startOfDay
        let week = records.filter { $0.date >= weekStart }
        Section("本周") {
            HStack {
                summaryItem("\(Set(week.map { $0.date.startOfDay }).count)", "运动天数")
                summaryItem("\(Int(week.reduce(0) { $0 + $1.durationMinutes }))", "分钟")
                summaryItem("\(Int(week.reduce(0) { $0 + $1.calories }))", "千卡")
            }
        }
    }

    private func summaryItem(_ value: String, _ title: String) -> some View {
        VStack {
            Text(value).font(.title3.bold().monospacedDigit())
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    private func importFromHealth() async {
        await health.requestAuthorization()
        let existing = Set(records.compactMap(\.healthWorkoutID))
        let summaries = await health.recentWorkouts(days: 30)
        var count = 0
        for s in summaries where !existing.contains(s.id.uuidString) {
            let ex = ExerciseLibrary.fromHealth(s.type)
            // 设备记录了消耗就用设备值（通常基于心率，更准）；否则按 MET 与身体数据推算
            let kcal = s.calories ?? CalorieCalculator.exerciseCalories(met: ex.met, minutes: s.durationMinutes, body: profile.body)
            let r = WorkoutRecord(date: s.start, exerciseName: ex.name, category: ex.category,
                                  durationMinutes: s.durationMinutes, met: ex.met, calories: kcal,
                                  distanceKm: s.distanceKm ?? 0, note: "来自 \(s.sourceName)",
                                  healthWorkoutID: s.id.uuidString, importedFromHealth: true)
            context.insert(r)
            count += 1
        }
        importMessage = count > 0 ? "已导入最近 30 天的 \(count) 条体能训练" : "没有新的体能训练可导入（已排除本 App 写入的记录）"
    }
}

struct WorkoutRow: View {
    let record: WorkoutRecord
    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text(record.exerciseName)
                    if record.importedFromHealth {
                        Image(systemName: "heart.fill").font(.caption2).foregroundStyle(.pink)
                    }
                }
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Text("\(Int(record.calories)) 千卡").monospacedDigit()
        }
    }

    private var detail: String {
        var parts = ["\(Int(record.durationMinutes.rounded())) 分钟"]
        if record.distanceKm > 0 { parts.append(String(format: "%.2f km", record.distanceKm)) }
        if record.sets > 0 {
            parts.append("\(record.sets)×\(record.reps)" + (record.weightKg > 0 ? " @\(record.weightKg.cleanString)kg" : ""))
        }
        parts.append(record.date.formatted(date: .omitted, time: .shortened))
        return parts.joined(separator: " · ")
    }
}

/// 快速记录有氧、球类、柔韧等（力量训练请用「开始训练」逐组记录）
struct ExercisePickerView: View {
    @Bindable var profile: UserProfile
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \CustomExercise.createdAt, order: .reverse) private var customs: [CustomExercise]
    @State private var query = ""

    var body: some View {
        NavigationStack {
            List {
                let mine = customs.map(\.asExercise).filter { !$0.isStrength && (query.isEmpty || $0.name.contains(query)) }
                if !mine.isEmpty {
                    Section("我的动作") {
                        ForEach(mine) { ex in
                            NavigationLink(ex.name) { WorkoutLogView(exercise: ex, profile: profile) { dismiss() } }
                        }
                    }
                }
                ForEach(ExerciseCategory.allCases.filter { $0 != .strength }) { cat in
                    let items = ExerciseLibrary.byCategory(cat).filter { query.isEmpty || $0.name.contains(query) }
                    if !items.isEmpty {
                        Section(cat.title) {
                            ForEach(items) { ex in
                                NavigationLink {
                                    WorkoutLogView(exercise: ex, profile: profile) { dismiss() }
                                } label: {
                                    HStack {
                                        Text(ex.name)
                                        Spacer()
                                        Text("MET \(ex.met.cleanString)").font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .searchable(text: $query, prompt: "搜索运动")
            .navigationTitle("选择运动")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } } }
        }
    }
}

struct WorkoutLogView: View {
    let exercise: Exercise
    @Bindable var profile: UserProfile
    var onSaved: () -> Void
    @Environment(\.modelContext) private var context
    @Environment(HealthKitManager.self) private var health
    @State private var date = Date.now
    @State private var minutes: Double = 30
    @State private var distance: Double = 0
    @State private var sets = 3
    @State private var reps = 12
    @State private var weight: Double = 0
    @State private var restSeconds = 60
    @State private var note = ""

    private var effectiveMinutes: Double {
        exercise.isStrength ? CalorieCalculator.strengthMinutes(sets: sets, restSeconds: restSeconds) : minutes
    }
    private var met: Double {
        CalorieCalculator.adjustedMET(for: exercise, minutes: effectiveMinutes, distanceKm: distance)
    }
    private var calories: Double {
        CalorieCalculator.exerciseCalories(met: met, minutes: effectiveMinutes, body: profile.body)
    }

    var body: some View {
        Form {
            Section {
                DatePicker("开始时间", selection: $date, in: ...Date.now)
                if exercise.isStrength {
                    Stepper("组数：\(sets)", value: $sets, in: 1...20)
                    Stepper("每组次数：\(reps)", value: $reps, in: 1...100)
                    Stepper(value: $weight, in: 0...300, step: 2.5) {
                        LabeledContent("重量", value: weight > 0 ? "\(weight.cleanString) kg" : "自重")
                    }
                    Stepper("组间休息：\(restSeconds) 秒", value: $restSeconds, in: 0...300, step: 15)
                } else {
                    Stepper(value: $minutes, in: 1...600, step: 5) {
                        LabeledContent("时长", value: "\(Int(minutes)) 分钟")
                    }
                    if exercise.usesDistance {
                        LabeledContent("距离（km）") {
                            TextField("可选", value: $distance, format: .number)
                                .keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                        }
                    }
                }
                TextField("备注", text: $note)
            }

            Section {
                LabeledContent("预计消耗", value: "\(Int(calories)) 千卡")
                if exercise.isStrength {
                    LabeledContent("估计用时", value: "\(Int(effectiveMinutes.rounded())) 分钟")
                }
                if distance > 0, effectiveMinutes > 0 {
                    let pace = effectiveMinutes / distance
                    LabeledContent("配速", value: String(format: "%d'%02d\" /km", Int(pace), Int((pace - floor(pace)) * 60)))
                }
            } footer: {
                Text("按你的基础代谢（\(Int(CalorieCalculator.bmr(profile.body))) 千卡/天，由身高 \(Int(profile.heightCm)) cm、体重 \(profile.weightKg.cleanString) kg、年龄、性别推算）× MET \(met.cleanString) × 时长计算。\(distance > 0 && exercise.speedModel != .none ? "已根据配速修正 MET。" : "")")
            }
        }
        .navigationTitle(exercise.name)
        .toolbar {
            Button("保存") {
                let r = WorkoutRecord(date: date, exerciseName: exercise.name, category: exercise.category,
                                      durationMinutes: effectiveMinutes, met: met, calories: calories,
                                      sets: exercise.isStrength ? sets : 0, reps: exercise.isStrength ? reps : 0,
                                      weightKg: weight, distanceKm: distance, note: note)
                if let c = exercise.custom { r.musclesRaw = c.musclesRaw }
                RecordStore.addWorkout(r, exercise: exercise, context: context, health: health)
                onSaved()
            }
        }
    }
}

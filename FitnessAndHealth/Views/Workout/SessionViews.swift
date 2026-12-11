import SwiftUI
import SwiftData
import UIKit
import Charts

/// 训练进行中 / 编辑已结束的训练
struct SessionView: View {
    @Bindable var session: WorkoutSession
    @Bindable var profile: UserProfile
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(HealthKitManager.self) private var health
    @Query private var sessions: [WorkoutSession]
    @Query private var records: [WorkoutRecord]
    @State private var exercises: [SessionExercise] = []
    @State private var showPicker = false
    @State private var detailFor: Exercise?
    @State private var restEnd: Date?
    @State private var restTotal: Double = 90
    @State private var summary: FinishSummary?
    @State private var confirmDiscard = false
    @State private var loaded = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    header
                    ForEach($exercises) { $ex in
                        ExerciseCard(exercise: $ex, sessionUID: session.uid, sessions: sessions,
                                     onSetDone: { startRest(ex.restSeconds) },
                                     onDetail: { detailFor = ExerciseLibrary.named(ex.name) },
                                     onDelete: { exercises.removeAll { $0.id == ex.id } })
                    }
                    Button { showPicker = true } label: {
                        Label("添加动作", systemImage: "plus").frame(maxWidth: .infinity).padding(.vertical, 6)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.mint1)
                    if session.isActive {
                        Button("放弃这次训练", role: .destructive) { confirmDiscard = true }.font(.footnote).padding(.top, 8)
                    }
                }
                .padding()
                .padding(.bottom, restEnd == nil ? 0 : 80)
            }
            .background(Color(.systemGroupedBackground))
            .scrollDismissesKeyboard(.interactively)
            .overlay(alignment: .bottom) { if let restEnd { RestTimerBar(end: $restEnd, total: $restTotal, endDate: restEnd) } }
            .navigationTitle(session.isActive ? "训练中" : "编辑训练")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(session.isActive ? "收起" : "取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(session.isActive ? "完成" : "保存") { finish() }.bold()
                }
                ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("完成") { hideKeyboard() } }
            }
            .sheet(isPresented: $showPicker) {
                NavigationStack {
                    ExerciseLibraryView(profile: profile, onPick: { e in
                        exercises.append(SessionExercise(exercise: e))
                        showPicker = false
                    })
                }
            }
            .sheet(item: $detailFor) { e in NavigationStack { ExerciseDetailView(exercise: e, profile: profile) } }
            .sheet(item: Binding(get: { summary.map { SummaryBox(value: $0) } }, set: { if $0 == nil { summary = nil } })) { box in
                FinishSummaryView(summary: box.value) { dismiss() }
                    .presentationDetents([.medium])
            }
            .confirmationDialog("放弃后这次训练不会保存", isPresented: $confirmDiscard, titleVisibility: .visible) {
                Button("放弃训练", role: .destructive) { context.delete(session); dismiss() }
            }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                exercises = session.exercises
            }
            .onChange(of: exercises) { _, new in session.exercises = new }
            .onChange(of: restEnd) { _, end in RestNotifier.schedule(at: end) }
        }
    }

    private var header: some View {
        Card {
            TextField(session.displayTitle, text: $session.title).font(.title3.bold())
            HStack {
                if session.isActive {
                    TimelineView(.periodic(from: .now, by: 1)) { _ in
                        stat(Self.clock(session.duration), "用时")
                    }
                } else {
                    DatePicker("", selection: $session.startedAt).labelsHidden()
                }
                stat("\(exercises.reduce(0) { $0 + $1.doneSets.count })", "完成组数")
                stat("\(Int(exercises.reduce(0) { $0 + $1.volume }))", "容量 kg")
            }
        }
    }

    private func stat(_ v: String, _ t: String) -> some View {
        VStack {
            Text(v).font(.title3.bold().monospacedDigit())
            Text(t).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    static func clock(_ t: TimeInterval) -> String {
        let s = Int(t)
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s % 3600 / 60, s % 60) : String(format: "%02d:%02d", s / 60, s % 60)
    }

    private func startRest(_ seconds: Int) {
        guard session.isActive, seconds > 0 else { return }
        restTotal = Double(seconds)
        Task {
            // 第一次开始组间休息时才请求通知权限
            await RestNotifier.requestPermission()
            restEnd = .now.addingTimeInterval(Double(seconds))
        }
    }

    private func finish() {
        hideKeyboard()
        session.exercises = exercises
        if session.isActive {
            let sum = SessionStore.finish(session, profile: profile, sessions: sessions, context: context, health: health)
            if sum.sets == 0 { context.delete(session); dismiss(); return }
            summary = sum
        } else {
            SessionStore.refreshRecord(for: session, records: records, profile: profile, sessions: sessions)
            dismiss()
        }
    }

    private func hideKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
}

private struct SummaryBox: Identifiable {
    let id = UUID()
    let value: FinishSummary
}

struct ExerciseCard: View {
    @Binding var exercise: SessionExercise
    let sessionUID: String
    let sessions: [WorkoutSession]
    var onSetDone: () -> Void
    var onDetail: () -> Void
    var onDelete: () -> Void
    @Query(sort: \BarPathSession.date) private var barPaths: [BarPathSession]
    @State private var analyzing = false
    @State private var viewing: BarPathSession?

    /// 杠铃/史密斯类动作可以分析轨迹
    private var supportsBarPath: Bool {
        guard let e = ExerciseLibrary.named(exercise.name) else { return false }
        return e.equipment == .barbell || e.equipment == .smith || BarPathLift.all.contains(e.name)
    }
    private var linkedPaths: [BarPathSession] {
        barPaths.filter { $0.workoutSessionUID == sessionUID && $0.exerciseName == exercise.name }
    }
    private var currentWeight: Double {
        exercise.sets.last(where: \.done)?.weight ?? exercise.sets.first?.weight ?? 0
    }

    var body: some View {
        Card {
            HStack {
                Button(action: onDetail) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(exercise.name).font(.headline).foregroundStyle(.primary)
                        if let best = bestText { Text(best).font(.caption).foregroundStyle(.secondary) }
                    }
                }
                Spacer()
                Menu {
                    Button { onDetail() } label: { Label("动作详情与历史", systemImage: "info.circle") }
                    if supportsBarPath {
                        Button { analyzing = true } label: { Label("分析杠铃轨迹", systemImage: "point.topleft.down.to.point.bottomright.curvepath") }
                    }
                    Menu("组间休息 \(exercise.restSeconds) 秒") {
                        ForEach([0, 30, 60, 90, 120, 180, 240], id: \.self) { s in
                            Button(s == 0 ? "不计时" : "\(s) 秒") { exercise.restSeconds = s }
                        }
                    }
                    Button(role: .destructive) { onDelete() } label: { Label("删除动作", systemImage: "trash") }
                } label: {
                    Image(systemName: "ellipsis.circle").font(.title3)
                }
            }

            HStack {
                Text("组").frame(width: 30)
                Text("上次").frame(maxWidth: .infinity)
                ForEach(columns, id: \.self) { Text($0).frame(width: 64) }
                Image(systemName: "checkmark").frame(width: 34)
            }
            .font(.caption).foregroundStyle(.secondary)

            ForEach(Array(exercise.sets.enumerated()), id: \.element.id) { i, _ in
                SetRow(set: $exercise.sets[i], index: workingIndex(i), recordType: exercise.recordType,
                       previous: SessionStore.previousSet(exercise.name, index: i, sessions: sessions, excluding: sessionUID),
                       onDone: onSetDone)
                    .contextMenu {
                        Button(role: .destructive) { exercise.sets.remove(at: i) } label: { Label("删除这组", systemImage: "trash") }
                    }
            }

            if !linkedPaths.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack {
                        ForEach(linkedPaths) { p in
                            Button { viewing = p } label: {
                                Label("\(p.weightKg.cleanString)kg · \(p.repCount)次" + (p.meanVelocity > 0 ? String(format: " · %.2fm/s", p.meanVelocity) : ""),
                                      systemImage: "point.topleft.down.to.point.bottomright.curvepath")
                                    .font(.caption)
                            }
                            .buttonStyle(.bordered)
                        }
                    }
                }
            }

            HStack {
                Button {
                    var s = exercise.sets.last ?? WorkoutSet()
                    s.id = UUID(); s.done = false
                    if s.kind == .warmup { s.kind = .working }
                    exercise.sets.append(s)
                } label: { Label("加一组", systemImage: "plus") }
                Spacer()
                if exercise.sets.count > 1 {
                    Button { exercise.sets.removeLast() } label: { Label("减一组", systemImage: "minus") }
                        .foregroundStyle(.secondary)
                }
            }
            .font(.subheadline)
            .buttonStyle(.borderless)
        }
        .sheet(isPresented: $analyzing) {
            BarPathNewView(exerciseName: exercise.name, weightKg: currentWeight, workoutSessionUID: sessionUID)
        }
        .sheet(item: $viewing) { p in
            NavigationStack {
                BarPathResultView(recording: BarPathRecording(session: p), title: p.exerciseName)
                    .toolbar { Button("关闭") { viewing = nil } }
            }
        }
    }

    private var columns: [String] {
        switch exercise.recordType {
        case .weightReps: return ["kg", "次"]
        case .reps: return ["次"]
        case .time: return ["秒"]
        case .distanceTime: return ["km", "分钟"]
        }
    }

    /// 正式组编号（热身组显示"热"）
    private func workingIndex(_ i: Int) -> String {
        let s = exercise.sets[i]
        if s.kind != .working { return s.kind.short }
        return "\(exercise.sets[...i].filter { $0.kind == .working }.count)"
    }

    private var bestText: String? {
        guard exercise.recordType == .weightReps else { return nil }
        let best = SessionStore.best1RM(exercise.name, sessions: sessions, excluding: sessionUID)
        return best > 0 ? "历史最佳 1RM ≈ \(best.cleanStringOne) kg" : nil
    }
}

struct SetRow: View {
    @Binding var set: WorkoutSet
    let index: String
    let recordType: RecordType
    let previous: WorkoutSet?
    var onDone: () -> Void

    var body: some View {
        HStack {
            Button { set.kind = set.kind.next } label: {
                Text(index).font(.subheadline.bold())
                    .frame(width: 30, height: 30)
                    .background(kindColor.opacity(0.18), in: RoundedRectangle(cornerRadius: 6))
                    .foregroundStyle(kindColor)
            }
            .buttonStyle(.borderless)

            Text(previous.map { $0.summary(recordType) } ?? "—")
                .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
                .onTapGesture { if let previous { fill(from: previous) } }

            switch recordType {
            case .weightReps:
                field($set.weight, placeholder: previous?.weight)
                intField($set.reps, placeholder: previous?.reps)
            case .reps:
                intField($set.reps, placeholder: previous?.reps)
            case .time:
                field($set.seconds, placeholder: previous?.seconds)
            case .distanceTime:
                field($set.distanceKm, placeholder: previous?.distanceKm)
                field(Binding(get: { set.seconds / 60 }, set: { set.seconds = $0 * 60 }), placeholder: previous.map { $0.seconds / 60 })
            }

            Button {
                if !set.done, let previous, isEmpty { fill(from: previous) }
                set.done.toggle()
                if set.done {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    onDone()
                }
            } label: {
                Image(systemName: set.done ? "checkmark.square.fill" : "square")
                    .font(.title2)
                    .foregroundStyle(set.done ? Color.mint1 : .secondary)
            }
            .buttonStyle(.borderless)
            .frame(width: 34)
        }
        .padding(.vertical, 2)
        .background(set.done ? Color.mint1.opacity(0.08) : .clear, in: RoundedRectangle(cornerRadius: 6))
    }

    private var kindColor: Color {
        switch set.kind {
        case .warmup: return .orange
        case .working: return .primary
        case .drop: return .purple
        case .failure: return .red
        }
    }

    private var isEmpty: Bool {
        switch recordType {
        case .weightReps: return set.reps == 0
        case .reps: return set.reps == 0
        case .time: return set.seconds == 0
        case .distanceTime: return set.distanceKm == 0
        }
    }

    private func fill(from p: WorkoutSet) {
        if set.weight == 0 { set.weight = p.weight }
        if set.reps == 0 { set.reps = p.reps }
        if set.seconds == 0 { set.seconds = p.seconds }
        if set.distanceKm == 0 { set.distanceKm = p.distanceKm }
    }

    private func field(_ v: Binding<Double>, placeholder: Double?) -> some View {
        TextField(placeholder.map { $0.cleanString } ?? "0",
                  value: Binding(get: { v.wrappedValue == 0 ? nil : v.wrappedValue }, set: { v.wrappedValue = $0 ?? 0 }),
                  format: .number)
            .keyboardType(.decimalPad)
            .multilineTextAlignment(.center)
            .frame(width: 64)
            .padding(.vertical, 5)
            .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 6))
    }

    private func intField(_ v: Binding<Int>, placeholder: Int?) -> some View {
        TextField(placeholder.map(String.init) ?? "0",
                  value: Binding(get: { v.wrappedValue == 0 ? nil : v.wrappedValue }, set: { v.wrappedValue = $0 ?? 0 }),
                  format: .number)
            .keyboardType(.numberPad)
            .multilineTextAlignment(.center)
            .frame(width: 64)
            .padding(.vertical, 5)
            .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 6))
    }
}

/// 组间休息倒计时
struct RestTimerBar: View {
    @Binding var end: Date?
    @Binding var total: Double
    let endDate: Date

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { ctx in
            let left = max(0, endDate.timeIntervalSince(ctx.date))
            HStack(spacing: 14) {
                ZStack {
                    Circle().stroke(Color.mint1.opacity(0.2), lineWidth: 4)
                    Circle().trim(from: 0, to: left / max(total, 1))
                        .stroke(Color.mint1, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
                .frame(width: 34, height: 34)
                VStack(alignment: .leading) {
                    Text("组间休息").font(.caption).foregroundStyle(.secondary)
                    Text(SessionView.clock(left)).font(.title2.bold().monospacedDigit())
                }
                Spacer()
                Button("-15") { shift(-15) }.buttonStyle(.bordered)
                Button("+15") { shift(15) }.buttonStyle(.bordered)
                Button("跳过") { end = nil }.buttonStyle(.borderedProminent).tint(.mint1)
            }
            .padding()
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
            .padding(.horizontal)
            .padding(.bottom, 8)
        }
        .task(id: endDate) {
            let wait = endDate.timeIntervalSinceNow
            if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
            guard !Task.isCancelled, end == endDate else { return }
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            end = nil
        }
    }

    private func shift(_ s: Double) {
        guard let e = end else { return }
        let n = max(Date.now.addingTimeInterval(1), e.addingTimeInterval(s))
        total = max(total + s, 1)
        end = n
    }
}

struct FinishSummaryView: View {
    let summary: FinishSummary
    var onClose: () -> Void

    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "checkmark.seal.fill").font(.system(size: 48)).foregroundStyle(Color.mint1)
            Text("训练完成").font(.title2.bold())
            HStack {
                item("\(Int(summary.minutes))", "分钟")
                item("\(summary.sets)", "组")
                item("\(Int(summary.volume))", "容量 kg")
                item("\(Int(summary.calories))", "千卡")
            }
            if !summary.prs.isEmpty {
                Label("破纪录：\(summary.prs.joined(separator: "、"))", systemImage: "trophy.fill")
                    .foregroundStyle(.orange).font(.subheadline)
            }
            Button("好") { onClose() }.buttonStyle(.borderedProminent).tint(.mint1)
        }
        .padding()
        .interactiveDismissDisabled()
    }

    private func item(_ v: String, _ t: String) -> some View {
        VStack {
            Text(v).font(.title3.bold().monospacedDigit())
            Text(t).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}

/// 动作历史：最大重量、估算 1RM、容量曲线、每次的组
struct ExerciseHistoryView: View {
    let name: String
    let recordType: RecordType
    @Query(sort: \WorkoutSession.startedAt, order: .reverse) private var sessions: [WorkoutSession]

    var body: some View {
        let items = SessionStore.history(of: name, in: sessions)
        if items.isEmpty {
            Section("历史") { Text("还没有记录").foregroundStyle(.secondary) }
        } else {
            if recordType == .weightReps {
                let best1RM = items.map(\.exercise.best1RM).max() ?? 0
                let maxW = items.map(\.exercise.maxWeight).max() ?? 0
                let maxVol = items.map(\.exercise.volume).max() ?? 0
                Section("个人纪录") {
                    LabeledContent("最大重量", value: "\(maxW.cleanString) kg")
                    LabeledContent("估算 1RM（Epley）", value: "\(best1RM.cleanStringOne) kg")
                    LabeledContent("单次最大容量", value: "\(Int(maxVol)) kg")
                    LabeledContent("训练次数", value: "\(items.count)")
                }
                Section("趋势") {
                    HistoryChart(items: items)
                }
            }
            Section("历史记录") {
                ForEach(items.prefix(30)) { h in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(h.date.formatted(.dateTime.year().month().day().locale(.zhCN)))
                            Spacer()
                            if recordType == .weightReps { Text("容量 \(Int(h.exercise.volume)) kg").foregroundStyle(.secondary) }
                        }
                        .font(.subheadline)
                        Text(h.exercise.doneSets.map { ($0.kind == .warmup ? "热 " : "") + $0.summary(recordType) }.joined(separator: "  "))
                            .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }
}

private struct HistoryChart: View {
    let items: [ExerciseHistoryItem]
    var body: some View {
        Chart {
            ForEach(items) { h in
                LineMark(x: .value("日期", h.date), y: .value("1RM", h.exercise.best1RM))
                    .foregroundStyle(by: .value("指标", "估算 1RM"))
                PointMark(x: .value("日期", h.date), y: .value("1RM", h.exercise.best1RM))
                    .foregroundStyle(by: .value("指标", "估算 1RM"))
                LineMark(x: .value("日期", h.date), y: .value("最大重量", h.exercise.maxWeight))
                    .foregroundStyle(by: .value("指标", "最大重量"))
            }
        }
        .chartForegroundStyleScale(["估算 1RM": Color.exerciseRing, "最大重量": Color.mint1])
        .chartYScale(domain: .automatic(includesZero: false))
        .frame(height: 160)
    }
}

import UserNotifications

/// 组间休息结束的本地通知：锁屏或切到其他 App 时也能提醒
enum RestNotifier {
    private static let id = "rest-timer"

    static func requestPermission() async {
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
    }

    static func schedule(at end: Date?) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [id])
        guard let end, end.timeIntervalSinceNow > 1 else { return }
        let content = UNMutableNotificationContent()
        content.title = "休息结束"
        content.body = "开始下一组吧 💪"
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: end.timeIntervalSinceNow, repeats: false)
        center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }
}

import SwiftUI

/// 本周计划：今天高亮，休息日不可选
struct PlanListView: View {
    let store: WatchStore

    private var today: Int { (Calendar.current.component(.weekday, from: .now) + 5) % 7 }
    private static let weekdayNames = ["周一", "周二", "周三", "周四", "周五", "周六", "周日"]

    var body: some View {
        Group {
            if let plan = store.plan {
                ScrollViewReader { proxy in
                    List {
                        Section {
                            ForEach(plan.sortedDays) { day in
                                NavigationLink(value: day) { row(day) }
                                    .disabled(day.isRest || day.exercises.isEmpty)
                                    .id(day.weekdayIndex)
                            }
                        } header: {
                            Text(plan.planTitle).lineLimit(2)
                        }
                    }
                    .onAppear { proxy.scrollTo(today, anchor: .center) }
                }
                .navigationDestination(for: WatchPlanDay.self) { day in
                    DayDetailView(store: store, day: day, isToday: day.weekdayIndex == today)
                }
            } else {
                ScrollView {
                    VStack(spacing: 10) {
                        Image(systemName: "iphone.and.arrow.forward")
                            .font(.system(size: 34))
                            .foregroundStyle(Color.mint1)
                        Text("请先在 iPhone 上生成训练计划并打开 App")
                            .font(.headline)
                            .multilineTextAlignment(.center)
                        Text("计划会自动同步到手表")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.top, 8)
                }
            }
        }
        .navigationTitle("训练")
    }

    private func row(_ day: WatchPlanDay) -> some View {
        let isToday = day.weekdayIndex == today
        return HStack(spacing: 8) {
            Text(Self.weekdayNames[day.weekdayIndex])
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(isToday ? Color.black : (day.isRest ? Color.secondary : Color.primary))
                .frame(width: 36, height: 36)
                .background(isToday ? Color.mint1 : Color.white.opacity(0.12), in: Circle())
            VStack(alignment: .leading, spacing: 1) {
                Text(day.isRest ? "休息日" : day.title)
                    .font(.headline)
                    .lineLimit(1)
                    .foregroundStyle(day.isRest ? .secondary : .primary)
                if !day.isRest {
                    Text(isToday ? "今天 · \(day.exercises.count) 个动作" : "\(day.exercises.count) 个动作")
                        .font(.footnote)
                        .foregroundStyle(isToday ? Color.mint1 : .secondary)
                }
            }
        }
        .padding(.vertical, 2)
    }
}

/// 某天的动作，开始训练
struct DayDetailView: View {
    let store: WatchStore
    let day: WatchPlanDay
    let isToday: Bool

    var body: some View {
        List {
            Section {
                Button {
                    store.start(day: day)
                } label: {
                    Label("开始训练", systemImage: "play.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                }
                .listRowBackground(Color.mint1.opacity(0.85).clipShape(RoundedRectangle(cornerRadius: 12)))
                .foregroundStyle(.black)
            } footer: {
                if !day.focus.isEmpty { Text(day.focus) }
            }
            Section("动作") {
                ForEach(day.exercises) { e in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(e.name).font(.headline)
                        Text(e.prescription).font(.footnote).foregroundStyle(.secondary)
                        if let last = lastText(e) {
                            Text("上次 " + last).font(.footnote).foregroundStyle(Color.mint1)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        .navigationTitle(isToday ? "今天" : day.title)
    }

    private func lastText(_ e: WatchPlanExercise) -> String? {
        guard let sets = store.plan?.previousSets[e.name], !sets.isEmpty else { return nil }
        let working = sets.filter { $0.kind != .warmup }
        return (working.isEmpty ? sets : working).prefix(3).map { $0.summary(e.recordType) }.joined(separator: " ")
    }
}

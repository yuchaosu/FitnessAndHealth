import SwiftUI
import SwiftData

@main
struct FitnessAndHealthApp: App {
    @State private var health = HealthKitManager.shared

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(health)
        }
        // 所有数据保存在本机 App 沙盒中的 SwiftData 数据库，不上云
        .modelContainer(for: [UserProfile.self, FoodEntry.self, WorkoutRecord.self,
                              WeightRecord.self, WorkoutPlan.self])
    }
}

struct RootView: View {
    @Query private var profiles: [UserProfile]
    @Environment(\.modelContext) private var context

    var body: some View {
        Group {
            if let profile = profiles.first {
                MainTabView(profile: profile)
            } else {
                OnboardingView()
            }
        }
        #if DEBUG
        .onAppear { DemoData.seedIfRequested(context) }
        #endif
    }
}

struct MainTabView: View {
    @Bindable var profile: UserProfile
    @Environment(HealthKitManager.self) private var health
    @Environment(\.scenePhase) private var scenePhase
    // 调试时可用启动参数 `-startTab N` 直接打开某个标签
    @State private var tab = UserDefaults.standard.integer(forKey: "startTab")

    var body: some View {
        TabView(selection: $tab) {
            // iOS 只显示 5 个标签，「我的」放到首页右上角
            Tab("首页", systemImage: "house", value: 0) { TodayView(profile: profile) }
            Tab("日历", systemImage: "calendar", value: 1) { CalendarView(profile: profile) }
            Tab("饮食", systemImage: "fork.knife", value: 2) { DietView(profile: profile) }
            Tab("运动", systemImage: "figure.run", value: 3) { WorkoutListView(profile: profile) }
            Tab("计划", systemImage: "list.bullet.clipboard", value: 4) { PlanView(profile: profile) }
        }
        .task {
            if !health.hasRequestedAuthorization { await health.requestAuthorization() }
            await health.refreshToday()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await health.refreshToday() } }
        }
    }
}

#if DEBUG
#Preview("整个 App") {
    MainTabView(profile: PreviewData.profile)
        .modelContainer(PreviewData.container)
        .environment(HealthKitManager.shared)
}
#endif

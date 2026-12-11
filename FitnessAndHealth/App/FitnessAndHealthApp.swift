import SwiftUI
import SwiftData

@main
struct FitnessAndHealthApp: App {
    @State private var health = HealthKitManager.shared
    @Environment(\.scenePhase) private var scenePhase

    // 所有数据保存在本机 App 沙盒中的 SwiftData 数据库，不上云
    // （显式创建容器，以便手表同步在后台收到训练时也能写入）
    private let container: ModelContainer = {
        let schema = Schema([UserProfile.self, FoodEntry.self, WorkoutRecord.self,
                             WeightRecord.self, WorkoutPlan.self, CustomFood.self, Recipe.self, RecipeBatch.self, CustomExercise.self, WorkoutSession.self, BarPathSession.self, PeriodDay.self])
        do { return try ModelContainer(for: schema) } catch { fatalError("无法打开数据库：\(error)") }
    }()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(health)
                // 日期、星期等统一按简体中文格式显示
                .environment(\.locale, Locale(identifier: "zh_CN"))
                .task {
                    WatchSync.shared.activate(container: container)
                    #if DEBUG
                    await KimiSelfTest.runIfRequested()
                    #endif
                }
        }
        .modelContainer(container)
        .onChange(of: scenePhase) { _, phase in
            // 回到前台时把最新计划和上次成绩推送到手表
            if phase == .active { WatchSync.shared.pushPlan(context: container.mainContext) }
        }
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
    @Environment(\.modelContext) private var context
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
        .watchSyncPrompt()
        .task {
            #if DEBUG
            // 调试截图：`-skipHealthAuth YES` 跳过「健康」授权弹窗
            if UserDefaults.standard.bool(forKey: "skipHealthAuth") { return }
            #endif
            if !health.hasRequestedAuthorization { await health.requestAuthorization() }
            await health.refreshToday()
            await BodyImporter.sync(context: context, profile: profile, health: health)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task {
                    await health.refreshToday()
                    // 体脂秤（如 Renpho）同步到「健康」的新称重
                    await BodyImporter.sync(context: context, profile: profile, health: health)
                }
            }
        }
        #if DEBUG
        .modifier(DebugScreen(profile: profile))
        #endif
    }
}

#if DEBUG
#Preview("整个 App") {
    MainTabView(profile: PreviewData.profile)
        .modelContainer(PreviewData.container)
        .environment(HealthKitManager.shared)
}
#endif

#if DEBUG
/// 调试：启动参数 `-debugScreen session|library|recipe|food|cycle|label|restaurant|credits|palette|planday|profile|aisettings`（restaurant 可配 `-debugRestaurant mcdonalds|popeyes|fiveguys|canes`） 直接打开某个界面，便于截图检查
private struct DebugScreen: ViewModifier {
    let profile: UserProfile
    @State private var screen = UserDefaults.standard.string(forKey: "debugScreen")
    @Query private var sessions: [WorkoutSession]
    @Query private var recipes: [Recipe]
    @Query(filter: #Predicate<WorkoutPlan> { $0.isActive }) private var plans: [WorkoutPlan]

    func body(content: Content) -> some View {
        content.fullScreenCover(isPresented: Binding(get: { screen != nil }, set: { if !$0 { screen = nil } })) {
            screenView
                // 调试页是直接全屏打开的，没有导航返回，左上角提供关闭按钮
                .overlay(alignment: .topLeading) {
                    Button { screen = nil } label: {
                        Image(systemName: "xmark").font(.body.weight(.semibold))
                            .frame(width: 36, height: 36)
                            .background(.regularMaterial, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .padding(.leading, 16)
                    .accessibilityLabel("关闭调试页")
                }
        }
    }

    @ViewBuilder private var screenView: some View {
            switch screen {
            case "session":
                if let s = sessions.first(where: \.isActive) { SessionView(session: s, profile: profile) }
            case "library":
                NavigationStack { ExerciseDetailView(exercise: ExerciseLibrary.named("深蹲")!, profile: profile) }
            case "recipe":
                if let r = recipes.first {
                    NavigationStack { BatchEditorView(mode: .newBatch(r), meal: .dinner, date: .now) {} }
                }
            case "cycle":
                NavigationStack { CycleHomeView() }
            case "label":
                CustomFoodFormView(prefill: LabelReading(
                    name: "全麦苏打饼干", brand: "示例",
                    per100: Per100(kcal: 433, protein: 9, carbs: 68, fat: 14), sugar: 6.5, sodiumMg: 720,
                    servingGrams: 30)) { _ in }
            case "restaurant":
                if let r = RestaurantMenus.all.first(where: { $0.id == (UserDefaults.standard.string(forKey: "debugRestaurant") ?? "popeyes") }) {
                    NavigationStack { RestaurantMenuView(restaurant: r, meal: .lunch, date: .now) {} }
                }
            case "credits":
                NavigationStack { ImageCreditsView() }
            case "palette":
                NavigationStack { RingPaletteView() }
            case "profile":
                ProfileView(profile: profile)
            case "aisettings":
                NavigationStack { AISettingsView() }
            case "planday":
                if let plan = plans.first, let day = plan.days.sorted(by: { $0.weekdayIndex < $1.weekdayIndex }).first(where: { !$0.isRest }) {
                    PlanDayEditView(plan: plan, profile: profile, draft: day)
                }
            case "food":
                FoodAmountView(ingredient: FoodDatabase.named("鸡腿")!.ingredient(), meal: .lunch, date: .now)
            default:
                EmptyView()
            }
    }
}
#endif

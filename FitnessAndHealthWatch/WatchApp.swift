import SwiftUI
import WatchKit

@main
struct FitnessAndHealthWatchApp: App {
    @WKApplicationDelegateAdaptor private var delegate: WatchAppDelegate

    var body: some Scene {
        WindowGroup {
            WatchRootView()
                .environment(\.locale, Locale(identifier: "zh_CN"))
                .tint(.mint1)
                .task {
                    PhoneConnector.shared.activate()
                    await WatchStore.shared.recoverIfNeeded()
                }
        }
    }
}

final class WatchAppDelegate: NSObject, WKApplicationDelegate {
    /// App 在训练中被系统终止后重新启动：接回训练会话
    func handleActiveWorkoutRecovery() {
        Task { @MainActor in await WatchStore.shared.recoverIfNeeded() }
    }
}

/// 手表只有训练模式：选计划日 → 训练 → 总结
struct WatchRootView: View {
    private let store = WatchStore.shared

    var body: some View {
        if let summary = store.summary {
            WorkoutSummaryView(summary: summary) { store.summary = nil }
        } else if store.training != nil {
            TrainingView(store: store)
        } else {
            NavigationStack { PlanListView(store: store) }
        }
    }
}

extension Color {
    static let mint1 = Color(red: 0.18, green: 0.78, blue: 0.60)
}

extension WatchSetKind {
    var color: Color {
        switch self {
        case .warmup: return .orange
        case .working: return .mint1
        case .drop: return .purple
        case .failure: return .red
        }
    }
}

/// 时长格式：mm:ss 或 h:mm:ss
func watchClock(_ t: TimeInterval) -> String {
    let s = max(0, Int(t))
    return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s % 3600 / 60, s % 60)
                     : String(format: "%02d:%02d", s / 60, s % 60)
}

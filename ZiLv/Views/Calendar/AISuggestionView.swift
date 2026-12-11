import SwiftUI

/// 规则建议下方的「用 Kimi 优化」：开关打开且设置了 Key 时才出现，点按才调用
struct AISuggestionView: View {
    /// 发送给模型的数据（同时作为缓存键：数据不变就不重复请求）
    let context: String
    let topic: SuggestionOptimizer.Topic
    @AppStorage(SuggestionOptimizer.enabledKey) private var enabled = false
    @State private var items: [String]?
    @State private var loading = false
    @State private var error: String?

    var body: some View {
        if enabled && FoodAIAnalyzer.isConfigured {
            VStack(alignment: .leading, spacing: 8) {
                if let items {
                    Label("\(AIProvider.current.shortName) 优化建议", systemImage: "sparkles").font(.subheadline.bold()).foregroundStyle(.purple)
                    ForEach(items, id: \.self) { s in
                        HStack(alignment: .top, spacing: 6) {
                            Text("•")
                            Text(s).fixedSize(horizontal: false, vertical: true)
                        }
                        .font(.subheadline)
                    }
                } else {
                    Button {
                        Task { await run() }
                    } label: {
                        HStack {
                            Label("用\(AIProvider.current.shortName)优化建议", systemImage: "sparkles")
                            if loading { Spacer(); ProgressView() }
                        }
                    }
                    .disabled(loading)
                    if let error { Text(error).font(.caption).foregroundStyle(.red) }
                }
            }
            .task(id: context) {
                items = SuggestionOptimizer.cached(context, topic: topic)
                error = nil
            }
        }
    }

    private func run() async {
        loading = true
        defer { loading = false }
        do { items = try await SuggestionOptimizer.optimize(context: context, topic: topic) }
        catch { self.error = error.localizedDescription }
    }
}

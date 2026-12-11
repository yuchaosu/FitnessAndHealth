import Foundation
import WatchConnectivity

/// 手表端 WatchConnectivity：接收 iPhone 推送的计划，把结束的训练可靠地传回 iPhone
@MainActor
final class PhoneConnector: NSObject, WCSessionDelegate {
    static let shared = PhoneConnector()

    private static let outboxKey = "watchOutbox"
    private var session: WCSession? { WCSession.isSupported() ? WCSession.default : nil }

    func activate() {
        guard let session, session.delegate == nil else { return }
        session.delegate = self
        session.activate()
    }

    /// 发送结束的训练：先放进待发送队列，会话可用时用 transferUserInfo 排队发送（手机不在身边也会稍后送达）
    func send(_ f: WatchFinishedSession) {
        guard let data = WatchCoding.encode(f) else { return }
        var outbox = UserDefaults.standard.array(forKey: Self.outboxKey) as? [Data] ?? []
        outbox.append(data)
        UserDefaults.standard.set(outbox, forKey: Self.outboxKey)
        flush()
    }

    private func flush() {
        guard let session, session.activationState == .activated else { return }
        let outbox = UserDefaults.standard.array(forKey: Self.outboxKey) as? [Data] ?? []
        for data in outbox { session.transferUserInfo([WatchFinishedSession.userInfoKey: data]) }
        UserDefaults.standard.removeObject(forKey: Self.outboxKey)
    }

    private func apply(_ data: Data?, clearIfMissing: Bool) {
        if let p = WatchCoding.decode(WatchPlanPayload.self, from: data) {
            WatchStore.shared.setPlan(p)
        } else if clearIfMissing {
            // iPhone 上没有进行中的计划
            WatchStore.shared.setPlan(nil)
        }
    }

    // MARK: WCSessionDelegate

    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        let data = session.receivedApplicationContext[WatchPlanPayload.contextKey] as? Data
        Task { @MainActor in
            self.apply(data, clearIfMissing: false)
            self.flush()
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        let data = applicationContext[WatchPlanPayload.contextKey] as? Data
        Task { @MainActor in self.apply(data, clearIfMissing: true) }
    }
}

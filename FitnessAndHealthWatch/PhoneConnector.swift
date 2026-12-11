import Foundation
import WatchConnectivity
import os

/// 手表端 WatchConnectivity：接收 iPhone 推送的计划，把结束的训练可靠地传回 iPhone
@MainActor
final class PhoneConnector: NSObject, WCSessionDelegate {
    static let shared = PhoneConnector()

    private static let outboxKey = "watchOutboxByUID"
    private static let log = Logger(subsystem: "com.ycsu.FitnessAndHealth.watchkitapp", category: "PhoneConnector")
    private var session: WCSession? { WCSession.isSupported() ? WCSession.default : nil }

    func activate() {
        // 旧版本的待发送队列（数组）迁移到按 uid 存的新队列
        if let old = UserDefaults.standard.array(forKey: "watchOutbox") as? [Data] {
            var outbox = Self.loadOutbox()
            for data in old {
                if let f = WatchCoding.decode(WatchFinishedSession.self, from: data) { outbox[f.uid] = data }
            }
            Self.saveOutbox(outbox)
            UserDefaults.standard.removeObject(forKey: "watchOutbox")
        }
        guard let session, session.delegate == nil else { return }
        session.delegate = self
        session.activate()
    }

    /// 发送结束的训练：先放进待发送队列（持久化，按 uid），再尝试发送
    func send(_ f: WatchFinishedSession) {
        guard let data = WatchCoding.encode(f) else { return }
        var outbox = Self.loadOutbox()
        outbox[f.uid] = data
        Self.saveOutbox(outbox)
        flush()
    }

    /// 已经交给 transferUserInfo 排队的 uid（本次运行内只排队一次）
    private var queuedUIDs = Set<String>()

    /// 待发送队列里的训练只有在 iPhone 回执确认后才删除：
    /// - iPhone 可连接：sendMessage 即时发送，收到回执即确认；
    /// - 不可连接：transferUserInfo 排队一次（手机不在身边也会稍后送达），等变为可连接时再用即时消息补发。
    /// iPhone 按训练 uid 去重，两种方式都送到也不会重复记录。
    private func flush() {
        guard let session, session.activationState == .activated else { return }
        for (uid, data) in Self.loadOutbox() {
            let payload: [String: Any] = [WatchFinishedSession.userInfoKey: data]
            if session.isReachable {
                session.sendMessage(payload, replyHandler: { reply in
                    let ok = reply["ok"] as? Bool == true
                    Task { @MainActor in
                        if ok {
                            Self.log.info("训练 \(uid, privacy: .public) 已送达 iPhone")
                            var outbox = Self.loadOutbox()
                            outbox[uid] = nil
                            Self.saveOutbox(outbox)
                        } else {
                            Self.log.error("iPhone 未能处理训练 \(uid, privacy: .public)，稍后重试")
                        }
                    }
                }, errorHandler: { error in
                    Self.log.error("即时发送失败，保留在队列：\(error.localizedDescription, privacy: .public)")
                })
            } else if !queuedUIDs.contains(uid) {
                queuedUIDs.insert(uid)
                session.transferUserInfo(payload)
            }
        }
    }

    private static func loadOutbox() -> [String: Data] {
        UserDefaults.standard.dictionary(forKey: outboxKey) as? [String: Data] ?? [:]
    }

    private static func saveOutbox(_ outbox: [String: Data]) {
        if outbox.isEmpty { UserDefaults.standard.removeObject(forKey: outboxKey) }
        else { UserDefaults.standard.set(outbox, forKey: outboxKey) }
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

    /// iPhone 变为可连接时，把还没发出的训练补发
    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        guard session.isReachable else { return }
        Task { @MainActor in self.flush() }
    }

    /// 排队传输失败：允许下次 flush 再排队（训练仍在待发送队列里）
    nonisolated func session(_ session: WCSession, didFinish userInfoTransfer: WCSessionUserInfoTransfer, error: Error?) {
        guard let error else { return }
        let uid = WatchCoding.decode(WatchFinishedSession.self,
                                     from: userInfoTransfer.userInfo[WatchFinishedSession.userInfoKey] as? Data)?.uid
        Self.log.error("排队传输失败：\(error.localizedDescription, privacy: .public)")
        Task { @MainActor in if let uid { self.queuedUIDs.remove(uid) } }
    }
}

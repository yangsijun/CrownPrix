import Combine
import WatchConnectivity

enum WCError: Error {
    case phoneNotReachable
    case submissionFailed
    case timeout
    case loadFailed
}

/// Resumes a continuation at most once, when a reply and a timeout race.
nonisolated final class ResumeOnce: @unchecked Sendable {
    private let lock = NSLock()
    private var resumed = false
    func claim() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard !resumed else { return false }
        resumed = true
        return true
    }
}

/// Main-actor state and UI-facing calls. WatchConnectivity calls the delegate
/// methods on its own queue, so they are nonisolated and hop to the main actor.
final class WatchConnectivityManager: NSObject, ObservableObject, WCSessionDelegate {
    static let shared = WatchConnectivityManager()
    @Published var isPhoneReachable = false

    func activate() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    // MARK: - Delegate (WatchConnectivity's queue)

    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: (any Error)?) {
        Task { @MainActor in
            let session = WCSession.default
            self.isPhoneReachable = session.isReachable
            self.syncAuthStatus(session.receivedApplicationContext)
            print("[WC-Watch] activated, reachable=\(session.isReachable)")
            self.requestAuthStatus()
            self.sendCarStyle()
            LapTraceStore.flushOutbox()
        }
    }

    nonisolated func session(_ session: WCSession, didFinish fileTransfer: WCSessionFileTransfer, error: (any Error)?) {
        // Delete before returning, so a flush cannot resend a finished file.
        LapTraceStore.didFinish(fileTransfer, error: error)
    }

    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        Task { @MainActor in
            let reachable = WCSession.default.isReachable
            self.isPhoneReachable = reachable
            print("[WC-Watch] reachability changed: \(reachable)")
            if reachable {
                self.requestAuthStatus()
                LapTraceStore.flushOutbox()
            }
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        let context = WCPayload(value: applicationContext)
        Task { @MainActor in self.syncAuthStatus(context.value) }
    }

    // MARK: - Auth and Pro state

    /// Asks the phone directly, so sign-in does not depend only on an
    /// application context that may never have arrived.
    func requestAuthStatus() {
        let session = WCSession.default
        guard session.activationState == .activated, session.isReachable else { return }
        Task {
            do {
                let reply = try await Self.send(WCPayload(value: ["type": "getAuthStatus"]))
                syncAuthStatus(reply.value)
            } catch {
                print("[WC-Watch] getAuthStatus failed: \(error.localizedDescription)")
            }
        }
    }

    /// Leaves the garage picks for the iPhone, which gets the latest one even
    /// if it is not reachable now.
    func sendCarStyle() {
        guard WCSession.default.activationState == .activated, let style = CarStyle.syncPayload else { return }
        do {
            try WCSession.default.updateApplicationContext(["carStyle": style, "sentAt": Date().timeIntervalSince1970])
        } catch {
            print("[WC-Watch] updateApplicationContext failed: \(error)")
        }
    }

    private static let playerIDKey = "gc.currentPlayerID"

    private func syncAuthStatus(_ context: [String: Any]) {
        if let style = context["carStyle"] as? [String: Any] {
            CarStyle.receive(style)
        }
        if let isPro = context["isPro"] as? Bool {
            ProStore.shared.setOwnedOnPhone(isPro)
        }
        if let authed = context["gcAuthenticated"] as? Bool {
            // Detect account change before setting isAuthenticated,
            // so no sync can run with stale local data.
            if authed, let newPlayerID = context["gcPlayerID"] as? String, !newPlayerID.isEmpty {
                let previousPlayerID = UserDefaults.standard.string(forKey: Self.playerIDKey)
                if let previous = previousPlayerID, previous != newPlayerID {
                    print("[WC-Watch] GC account changed: \(previous) → \(newPlayerID), clearing local records")
                    PersistenceManager.clearAllRecords()
                }
                UserDefaults.standard.set(newPlayerID, forKey: Self.playerIDKey)
            }
            print("[WC-Watch] GC auth status from phone: \(authed)")
            GameCenterManager.shared.isAuthenticated = authed
        }
    }

    // MARK: - Messages

    /// Sends a message and waits for the phone's reply. Runs off the main
    /// actor, so WatchConnectivity's reply callbacks never touch main-actor state.
    @concurrent
    nonisolated static func send(_ message: WCPayload, timeout: Duration = .seconds(10)) async throws -> WCPayload {
        let session = WCSession.default
        guard session.isReachable else {
            print("[WC-Watch] send failed — phone not reachable")
            throw WCError.phoneNotReachable
        }
        print("[WC-Watch] send: \(message.value["type"] ?? "?")")
        let once = ResumeOnce()
        return try await withCheckedThrowingContinuation { continuation in
            let timer = Task {
                try? await Task.sleep(for: timeout)
                guard !Task.isCancelled, once.claim() else { return }
                continuation.resume(throwing: WCError.timeout)
            }
            session.sendMessage(message.value, replyHandler: { reply in
                timer.cancel()
                guard once.claim() else { return }
                continuation.resume(returning: WCPayload(value: reply))
            }, errorHandler: { error in
                timer.cancel()
                guard once.claim() else { return }
                continuation.resume(throwing: error)
            })
        }
    }

    func transferScore(trackId: String, lapTime: TimeInterval) {
        let info: [String: Any] = ["type": "submitScore", "trackId": trackId, "lapTime": lapTime]
        sendOrQueue(info, label: "transferScore \(trackId) \(lapTime)")
    }

    func transferSectorTimes(trackId: String, times: [TimeInterval?]) {
        let rawTimes = times.map { $0 ?? -1.0 }
        let info: [String: Any] = ["type": "submitSectorTimes", "trackId": trackId, "times": rawTimes]
        sendOrQueue(info, label: "transferSectorTimes \(trackId)")
    }

    /// Sends now when the phone is reachable; otherwise, or on failure, queues
    /// it with transferUserInfo, which WatchConnectivity delivers later.
    private func sendOrQueue(_ info: [String: Any], label: String) {
        let payload = WCPayload(value: info)
        guard WCSession.default.isReachable else {
            print("[WC-Watch] \(label) via transferUserInfo (not reachable)")
            WCSession.default.transferUserInfo(info)
            return
        }
        Task {
            do {
                // Same long limit as sendConfirmed: a slow reply must not queue a second copy.
                let reply = try await Self.send(payload, timeout: .seconds(600))
                print("[WC-Watch] \(label) reply: \(reply.value)")
            } catch {
                print("[WC-Watch] \(label) failed, falling back to transferUserInfo: \(error.localizedDescription)")
                WCSession.default.transferUserInfo(payload.value)
            }
        }
    }

    /// Returns true only when the phone confirmed the Game Center submission;
    /// false means the score was queued via transferUserInfo (not confirmed).
    @discardableResult
    func transferScoreAsync(trackId: String, lapTime: TimeInterval) async throws -> Bool {
        let info: [String: Any] = ["type": "submitScore", "trackId": trackId, "lapTime": lapTime]
        return await sendConfirmed(info, label: "transferScoreAsync \(trackId)")
    }

    /// Returns true only when the phone confirmed the Game Center submission.
    @discardableResult
    func transferSectorTimesAsync(trackId: String, times: [TimeInterval?]) async throws -> Bool {
        let rawTimes = times.map { $0 ?? -1.0 }
        let info: [String: Any] = ["type": "submitSectorTimes", "trackId": trackId, "times": rawTimes]
        return await sendConfirmed(info, label: "transferSectorTimesAsync \(trackId)")
    }

    private func sendConfirmed(_ info: [String: Any], label: String) async -> Bool {
        let payload = WCPayload(value: info)
        guard WCSession.default.isReachable else {
            print("[WC-Watch] \(label) falling back to transferUserInfo (not reachable)")
            WCSession.default.transferUserInfo(info)
            return false
        }
        do {
            // A long limit: WatchConnectivity reports its own failure, and
            // giving up early on a slow confirm would submit twice.
            let reply = try await Self.send(payload, timeout: .seconds(600))
            guard reply.value["ok"] as? Bool == true else {
                print("[WC-Watch] \(label) rejected: \(reply.value)")
                throw WCError.submissionFailed
            }
            print("[WC-Watch] \(label) confirmed")
            return true
        } catch {
            print("[WC-Watch] \(label) failed, falling back to transferUserInfo: \(error.localizedDescription)")
            WCSession.default.transferUserInfo(payload.value)
            return false
        }
    }
}

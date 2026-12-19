import GameKit
import WatchConnectivity

/// Main-actor state. WatchConnectivity calls the delegate methods on its own
/// queue, so they are nonisolated and hop to the main actor.
final class PhoneConnectivityManager: NSObject, ObservableObject, WCSessionDelegate {
    static let shared = PhoneConnectivityManager()

    func activate() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    /// Last status GameKit reported, kept so it can be resent once the session
    /// activates or the watch app is installed.
    private var lastAuthStatus: (authenticated: Bool, playerID: String)?
    /// Last Pro state StoreKit reported on this phone.
    private var lastProStatus: Bool?

    func sendAuthStatus(_ authenticated: Bool, playerID: String = "") {
        lastAuthStatus = (authenticated, playerID)
        pushContext()
    }

    /// The watch checks StoreKit itself too; this covers a watch that cannot
    /// see the purchase yet.
    func sendProStatus(_ isPro: Bool) {
        lastProStatus = isPro
        pushContext()
    }

    func sendCarStyle() {
        pushContext()
    }

    /// updateApplicationContext replaces the whole context, so every value the
    /// watch needs goes out together.
    private func pushContext() {
        let session = WCSession.default
        // GameKit often answers before activation finishes; isPaired and
        // isWatchAppInstalled read false until then, so this would be dropped.
        // activationDidComplete resends it.
        guard session.activationState == .activated, session.isPaired, session.isWatchAppInstalled else { return }
        var context: [String: Any] = [
            // An unchanged context may not be delivered again, which would
            // strand a watch that lost its copy (e.g. after a reinstall).
            "sentAt": Date().timeIntervalSince1970
        ]
        if let auth = lastAuthStatus {
            context["gcAuthenticated"] = auth.authenticated
            context["gcPlayerID"] = auth.playerID
        }
        if let isPro = lastProStatus {
            context["isPro"] = isPro
        }
        if let style = CarStyle.syncPayload {
            context["carStyle"] = style
        }
        guard context.count > 1 else { return }
        do {
            try session.updateApplicationContext(context)
        } catch {
            print("[WC-Phone] updateApplicationContext failed: \(error)")
        }
    }

    // MARK: - Delegate (WatchConnectivity's queue)

    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: (any Error)?) {
        guard activationState == .activated else { return }
        Task { @MainActor in
            // Garage picks the watch left while this app was not running.
            self.receiveContext(WCSession.default.receivedApplicationContext)
            self.pushContext()
        }
    }
    nonisolated func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        let context = WCPayload(value: applicationContext)
        Task { @MainActor in self.receiveContext(context.value) }
    }
    nonisolated func sessionWatchStateDidChange(_ session: WCSession) {
        Task { @MainActor in self.pushContext() }
    }
    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}
    nonisolated func sessionDidDeactivate(_ session: WCSession) {
        WCSession.default.activate()
    }

    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any], replyHandler: @escaping ([String: Any]) -> Void) {
        let payload = WCPayload(value: message)
        let reply = WCReply(send: replyHandler)
        Task { @MainActor in self.handleMessage(payload.value, replyHandler: reply.send) }
    }

    nonisolated func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        let payload = WCPayload(value: userInfo)
        Task { @MainActor in self.handleUserInfo(payload.value) }
    }

    // MARK: - Handlers (main actor)

    private func receiveContext(_ context: [String: Any]) {
        if let style = context["carStyle"] as? [String: Any] {
            CarStyle.receive(style)
        }
    }

    private func handleMessage(_ message: [String: Any], replyHandler: @escaping ([String: Any]) -> Void) {
        guard let type = message["type"] as? String else {
            replyHandler(["error": "missing type"])
            return
        }
        print("[WC-Phone] received message: \(type)")

        switch type {
        case "getAuthStatus":
            let player = GKLocalPlayer.local
            var reply: [String: Any] = [:]
            if player.isAuthenticated {
                reply["gcAuthenticated"] = true
                reply["gcPlayerID"] = player.gamePlayerID
            }
            // When launched in the background GameKit may not have restored
            // the session yet, so "not signed in" here is not authoritative.
            // Sign-out still reaches the watch through the context.
            Task { @MainActor in
                // Only a positive answer: a phone that has not heard from
                // StoreKit yet must not revoke the watch's Pro.
                if ProStore.shared.isPro { reply["isPro"] = true }
                replyHandler(reply)
            }

        case "submitScore":
            guard let trackId = message["trackId"] as? String,
                  let lapTime = message["lapTime"] as? Double else {
                print("[WC-Phone] submitScore — invalid params")
                replyHandler(["ok": false])
                return
            }
            print("[WC-Phone] submitScore trackId=\(trackId) lapTime=\(lapTime)")
            Task {
                // 1. Submit to Game Center (existing -- unchanged)
                do {
                    try await GameCenterManager.shared.submitScore(trackId: trackId, lapTime: lapTime)
                    replyHandler(["ok": true])
                } catch {
                    print("[WC-Phone] submitScore failed: \(error)")
                    replyHandler(["ok": false, "error": error.localizedDescription])
                }

                // 2. Submit own lap time to Supabase (fire-and-forget)
                let player = GKLocalPlayer.local
                guard player.isAuthenticated else { return }
                guard !TrackRegistry.isDevelopmentTrack(trackId) else { return }
                let lapTimeMs = Int(lapTime * 1000)
                do {
                    try await SupabaseManager.shared.submitLapTime(
                        playerId: player.gamePlayerID,
                        playerName: player.displayName,
                        trackId: trackId,
                        lapTimeMs: lapTimeMs
                    )
                } catch {
                    print("[Supabase] submitLapTime failed: \(error)")
                }
            }

        case "submitSectorTimes":
            guard let trackId = message["trackId"] as? String,
                  let rawTimes = message["times"] as? [Double] else {
                replyHandler(["ok": false])
                return
            }
            let times: [TimeInterval?] = rawTimes.map { $0 < 0 ? nil : $0 }
            print("[WC-Phone] submitSectorTimes trackId=\(trackId) times=\(rawTimes)")
            Task {
                do {
                    try await GameCenterManager.shared.submitSectorTimes(trackId: trackId, times: times)
                    replyHandler(["ok": true])
                } catch {
                    print("[WC-Phone] submitSectorTimes failed: \(error)")
                    replyHandler(["ok": false, "error": error.localizedDescription])
                }
            }

        case "loadLeaderboard":
            guard let leaderboardId = message["leaderboardId"] as? String,
                  let topCount = message["topCount"] as? Int else {
                replyHandler(["entries": [], "localPlayer": NSNull()])
                return
            }
            print("[WC-Phone] loadLeaderboard id=\(leaderboardId) top=\(topCount)")
            Task {
                let result = await GameCenterManager.shared.loadLeaderboard(leaderboardId: leaderboardId, topCount: topCount)
                replyHandler(result)
            }

        case "loadBestSectorTimes":
            guard let trackId = message["trackId"] as? String else {
                replyHandler(["times": [-1.0, -1.0, -1.0]])
                return
            }
            Task {
                let times = await GameCenterManager.shared.loadGlobalBestSectorTimes(trackId: trackId)
                replyHandler(["times": times])
            }

        case "syncBestTimes":
            Task {
                let (bestTimes, noEntry) = await GameCenterManager.shared.loadMyBestTimes()
                replyHandler(["bestTimes": bestTimes, "noEntry": noEntry])
            }

        case "syncBestSectorTimes":
            Task {
                let bestSectorTimes = await GameCenterManager.shared.loadMyBestSectorTimes()
                replyHandler(["bestSectorTimes": bestSectorTimes])
            }

        case "loadSectorRecords":
            guard let trackId = message["trackId"] as? String else {
                replyHandler(["records": []])
                return
            }
            Task {
                let records = await GameCenterManager.shared.loadSectorRecords(trackId: trackId)
                let dicts: [[String: Any]] = records.map { record in
                    if let r = record {
                        return ["playerName": r.playerName, "time": r.time]
                    } else {
                        return ["playerName": "", "time": -1.0]
                    }
                }
                replyHandler(["records": dicts])
            }

        case "syncTrackBests":
            guard let trackId = message["trackId"] as? String,
                  !TrackRegistry.isDevelopmentTrack(trackId) else {
                replyHandler(["lapTime": -1.0, "sectorTimes": [-1.0, -1.0, -1.0]])
                return
            }
            Task {
                // Values: > 0 our record, 0 confirmed no entry, -1 load failed.
                var lapTime: Double = -1.0
                if let meta = TrackRegistry.track(byId: trackId) {
                    if let lbs = try? await GKLeaderboard.loadLeaderboards(IDs: [meta.leaderboardId]),
                       let lb = lbs.first,
                       let (local, _, _) = try? await lb.loadEntries(for: .global, timeScope: .allTime, range: NSRange(1...1)) {
                        if let entry = local, entry.score > 0 {
                            lapTime = Double(entry.score) / 1000.0
                        } else {
                            lapTime = 0
                        }
                    }
                }
                var sectors: [Double] = [-1.0, -1.0, -1.0]
                for i in 0..<3 {
                    if let lbs = try? await GKLeaderboard.loadLeaderboards(IDs: [LeaderboardIDs.sector(trackId, i)]),
                       let lb = lbs.first,
                       let (local, _, _) = try? await lb.loadEntries(for: .global, timeScope: .allTime, range: NSRange(1...1)) {
                        if let entry = local, entry.score > 0 {
                            sectors[i] = Double(entry.score) / 1000.0
                        } else {
                            sectors[i] = 0
                        }
                    }
                }
                replyHandler(["lapTime": lapTime, "sectorTimes": sectors])
            }

        case "loadChampionship":
            Task {
                let result = await GameCenterManager.shared.calculateChampionship()
                let entriesDicts: [[String: Any]] = result.standings.enumerated().map { (i, s) in
                    var d: [String: Any] = [
                        "rank": i + 1, "playerName": s.playerName,
                        "totalPoints": s.totalPoints, "tracksEntered": s.tracksEntered,
                        "isLocalPlayer": s.isLocalPlayer, "playerId": s.playerName
                    ]
                    d["trackResults"] = s.trackResults.map { [
                        "trackId": $0.trackId, "trackName": $0.trackName, "flag": $0.flag,
                        "rank": $0.rank, "points": $0.points
                    ] }
                    return d
                }
                var reply: [String: Any] = ["entries": entriesDicts]
                if let local = result.localPlayer,
                   let localIdx = result.standings.firstIndex(where: { $0.isLocalPlayer }) {
                    var ld = entriesDicts[localIdx]
                    ld["rank"] = localIdx + 1
                    reply["localPlayer"] = ld
                }
                replyHandler(reply)
            }

        case "submitLapTimeToSupabase":
            guard let trackId = message["trackId"] as? String,
                  !TrackRegistry.isDevelopmentTrack(trackId),
                  let lapTimeMs = message["lapTimeMs"] as? Int else {
                replyHandler(["ok": false])
                return
            }
            let player = GKLocalPlayer.local
            guard player.isAuthenticated else {
                replyHandler(["ok": false])
                return
            }
            Task {
                try? await SupabaseManager.shared.submitLapTime(
                    playerId: player.gamePlayerID,
                    playerName: player.displayName,
                    trackId: trackId,
                    lapTimeMs: lapTimeMs
                )
                replyHandler(["ok": true])
            }

        case "loadChampionshipDetail":
            guard let playerName = message["playerName"] as? String else {
                replyHandler(["error": "missing playerName"])
                return
            }
            Task {
                let result = await GameCenterManager.shared.calculateChampionship()
                if let standing = result.standings.first(where: { $0.playerName == playerName }) {
                    let rank = (result.standings.firstIndex(where: { $0.playerName == playerName }) ?? 0) + 1
                    let detail: [String: Any] = [
                        "playerName": standing.playerName,
                        "totalPoints": standing.totalPoints,
                        "tracksEntered": standing.tracksEntered,
                        "rank": rank,
                        "trackResults": standing.trackResults.map { [
                            "trackId": $0.trackId, "trackName": $0.trackName, "flag": $0.flag,
                            "rank": $0.rank, "points": $0.points
                        ] }
                    ]
                    replyHandler(["detail": detail])
                } else {
                    replyHandler(["error": "player not found"])
                }
            }

        default:
            replyHandler(["error": "unknown type"])
        }
    }

    /// Laps the watch recorded. The file is gone once this returns, so it is
    /// read here and stored on the main actor.
    nonisolated func session(_ session: WCSession, didReceive file: WCSessionFile) {
        guard file.metadata?["type"] as? String == "lapTrace",
              let data = try? Data(contentsOf: file.fileURL),
              let trace = try? JSONDecoder().decode(LapTrace.self, from: data) else { return }
        Task { @MainActor in LapStore.shared.add(trace) }
    }

    private func handleUserInfo(_ userInfo: [String: Any]) {
        guard let type = userInfo["type"] as? String else { return }
        print("[WC-Phone] received userInfo: \(type)")

        switch type {
        case "submitScore":
            guard let trackId = userInfo["trackId"] as? String,
                  let lapTime = userInfo["lapTime"] as? Double else { return }
            print("[WC-Phone] userInfo submitScore trackId=\(trackId) lapTime=\(lapTime)")
            // GC submission (existing, unchanged)
            Task { try? await GameCenterManager.shared.submitScore(trackId: trackId, lapTime: lapTime) }

            // Submit own lap time to Supabase (fire-and-forget)
            guard !TrackRegistry.isDevelopmentTrack(trackId) else { break }
            let player = GKLocalPlayer.local
            if player.isAuthenticated {
                let lapTimeMs = Int(lapTime * 1000)
                Task {
                    try? await SupabaseManager.shared.submitLapTime(
                        playerId: player.gamePlayerID,
                        playerName: player.displayName,
                        trackId: trackId,
                        lapTimeMs: lapTimeMs
                    )
                }
            }

        case "submitSectorTimes":
            guard let trackId = userInfo["trackId"] as? String,
                  let rawTimes = userInfo["times"] as? [Double] else { return }
            let times: [TimeInterval?] = rawTimes.map { $0 < 0 ? nil : $0 }
            print("[WC-Phone] userInfo submitSectorTimes trackId=\(trackId)")
            Task { try? await GameCenterManager.shared.submitSectorTimes(trackId: trackId, times: times) }

        default: break
        }
    }
}

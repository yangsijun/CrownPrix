import Combine
import Foundation

struct LeaderboardEntry: Identifiable {
    let id = UUID()
    let rank: Int
    let playerName: String
    let lapTime: TimeInterval
    let isLocalPlayer: Bool

    static func from(_ dict: [String: Any]) -> LeaderboardEntry? {
        guard let rank = dict["rank"] as? Int,
              let name = dict["playerName"] as? String,
              let lap = dict["lapTime"] as? Double,
              let isLocal = dict["isLocalPlayer"] as? Bool else { return nil }
        return LeaderboardEntry(rank: rank, playerName: name, lapTime: lap, isLocalPlayer: isLocal)
    }
}

struct LeaderboardData {
    let topEntries: [LeaderboardEntry]
    let localPlayer: LeaderboardEntry?
    let totalPlayerCount: Int
}

extension LeaderboardData {
    /// Entries read when placing a lap without waiting for Game Center.
    static let placementDepth = 100

    /// Where `lapTime` stands on this board, worked out from the other
    /// players' times, so it is known before Game Center shows the score
    /// (which can take a minute). Nil when the lap falls below the `fetched`
    /// entries read and the board has not caught up with it yet.
    func placement(of lapTime: TimeInterval, fetched: Int) -> (rank: Int, players: Int)? {
        let lapMs = Int(lapTime * 1000)
        func ms(_ time: TimeInterval) -> Int { Int((time * 1000).rounded()) }
        // The board already holds this lap, or a faster one of ours.
        if let local = localPlayer, ms(local.lapTime) <= lapMs {
            return (local.rank, totalPlayerCount)
        }
        let others = topEntries.filter { !$0.isLocalPlayer }
        // A tie ranks behind the earlier score, which is theirs.
        let ahead = others.filter { ms($0.lapTime) <= lapMs }.count
        guard ahead < others.count || topEntries.count < fetched else { return nil }
        let players = totalPlayerCount + (localPlayer == nil ? 1 : 0)
        return (ahead + 1, max(players, ahead + 1))
    }
}

final class GameCenterManager: ObservableObject {
    static let shared = GameCenterManager()
    @Published var isAuthenticated: Bool = false

    func submitScore(trackId: String, lapTime: TimeInterval) async throws {
        #if DEBUG
        if Self.isDevTrack(trackId) {
            print("[GC-Mock] submitScore intercepted: \(trackId) \(lapTime)")
            return
        }
        #endif
        // GC boards enforce scoreRangeStart 15000ms; a 0 here means a phantom
        // GameKit entry leaked into local storage — never upload it.
        guard lapTime >= 15 else {
            print("[GC] submitScore skipped — invalid lapTime \(lapTime) for \(trackId)")
            return
        }
        let confirmed = try await WatchConnectivityManager.shared.transferScoreAsync(trackId: trackId, lapTime: lapTime)
        if confirmed {
            PersistenceManager.recordUploadedLap(trackId: trackId, ms: Self.submittedMs(lapTime))
        }
    }

    func submitSectorTimes(trackId: String, times: [TimeInterval?]) async throws {
        #if DEBUG
        if Self.isDevTrack(trackId) {
            print("[GC-Mock] submitSectorTimes intercepted: \(trackId)")
            return
        }
        #endif
        let confirmed = try await WatchConnectivityManager.shared.transferSectorTimesAsync(trackId: trackId, times: times)
        if confirmed {
            for (i, t) in times.enumerated() {
                guard let t, t > 0 else { continue }
                PersistenceManager.recordUploadedSector(trackId: trackId, sector: i, ms: Self.submittedMs(t))
            }
        }
    }

    /// Milliseconds as a submission truncates them (Int(t * 1000)).
    private static func submittedMs(_ t: TimeInterval) -> Int { Int(t * 1000) }
    /// Milliseconds of a value read back from GC (already ms-precise).
    private static func gcMs(_ t: TimeInterval) -> Int { Int((t * 1000).rounded()) }

    func loadLeaderboard(leaderboardId: String, topCount: Int) async throws -> LeaderboardData {
        #if SCREENSHOTS
        if ScreenshotMode.screenName == "result" { return ScreenshotMode.resultBoard }
        #endif
        #if DEBUG
        if Self.isDevLeaderboard(leaderboardId) {
            return Self.mockLeaderboardData()
        }
        #endif
        let reply = try await sendMessageWithTimeout(["type": "loadLeaderboard", "leaderboardId": leaderboardId, "topCount": topCount])
        // The phone marks failures explicitly so an empty entry list means a
        // genuinely empty board, not a failed load.
        if reply["error"] as? Bool == true { throw WCError.loadFailed }
        let entries = (reply["entries"] as? [[String: Any]] ?? []).compactMap { LeaderboardEntry.from($0) }
        var local: LeaderboardEntry?
        if let localDict = reply["localPlayer"] as? [String: Any] {
            local = LeaderboardEntry.from(localDict)
        }
        let totalCount = reply["totalCount"] as? Int ?? entries.count
        return LeaderboardData(topEntries: entries, localPlayer: local, totalPlayerCount: totalCount)
    }

    func loadTopScores(leaderboardId: String, count: Int) async throws -> [LeaderboardEntry] {
        let data = try await loadLeaderboard(leaderboardId: leaderboardId, topCount: count)
        return data.topEntries
    }

    func loadGlobalBestSectorTimes(trackId: String) async -> [TimeInterval?] {
        #if DEBUG
        if Self.isDevTrack(trackId) {
            return Self.mockSectorTimes()
        }
        #endif
        do {
            let reply = try await sendMessageWithTimeout(["type": "loadBestSectorTimes", "trackId": trackId])
            return (reply["times"] as? [Double] ?? [-1, -1, -1]).map { raw -> TimeInterval? in
                if raw < 0 { return nil }        // load failed — global best unknown
                if raw == 0 { return .infinity } // board confirmed empty — any time is the global fastest
                return raw
            }
        } catch {
            return [nil, nil, nil]
        }
    }

    func syncTrackBests(trackId: String) async {
        guard isAuthenticated else {
            print("[GC] syncTrackBests skipped — not authenticated")
            return
        }
        #if DEBUG
        if Self.isDevTrack(trackId) { return }
        #endif
        do {
            let reply = try await sendMessageWithTimeout(["type": "syncTrackBests", "trackId": trackId])
            print("[GC] syncTrackBests reply for \(trackId): lapTime=\(reply["lapTime"] ?? "nil"), sectors=\(reply["sectorTimes"] ?? "nil")")
            // Values: > 0 our server record, 0 confirmed no entry, < 0 load failed.
            // The server is authoritative — see the merge rules in RecordSync.
            // This sync only reads: a local record the server lacks is left
            // for the full sync to upload.
            if let lapTime = reply["lapTime"] as? Double, lapTime >= 0 {
                _ = applyLap(trackId: trackId, server: lapTime > 0 ? lapTime : nil)
            }
            if let sectors = reply["sectorTimes"] as? [Double] {
                for (i, raw) in sectors.prefix(3).enumerated() where raw >= 0 {
                    _ = applySector(trackId: trackId, sector: i, server: raw > 0 ? raw : nil)
                }
            }
        } catch {
            print("[GC] syncTrackBests failed for \(trackId): \(error)")
        }
    }

    /// Server-authoritative merge. "bestTimes" holds our real server records,
    /// "noEntry" the tracks confirmed to have none; tracks in neither failed to
    /// load and are left untouched (treating a failure as "missing" would
    /// resurrect records deleted server-side).
    func syncBestTimes() async {
        guard isAuthenticated else { return }

        let gcTimes: [String: Double]
        let noEntry: [String]
        do {
            let reply = try await sendMessageWithTimeout(["type": "syncBestTimes"], timeout: Self.fullSyncTimeout)
            gcTimes = reply["bestTimes"] as? [String: Double] ?? [:]
            noEntry = reply["noEntry"] as? [String] ?? []
        } catch {
            return
        }

        // gcTime 0 is GameKit's phantom "no entry" localPlayerEntry — never persist it.
        var reported: [(String, TimeInterval?)] = gcTimes.filter { $0.value > 0 }.map { ($0.key, $0.value) }
        reported += noEntry.map { ($0, nil) }
        for (trackId, server) in reported where !TrackRegistry.isDevelopmentTrack(trackId) {
            if applyLap(trackId: trackId, server: server) == .upload,
               let local = PersistenceManager.getBestTime(trackId: trackId) {
                try? await submitScore(trackId: trackId, lapTime: local)
            }
        }
    }

    /// Applies the server's lap record (nil: confirmed no entry) to local
    /// storage by the rules in RecordSync, and returns what was decided.
    /// Uploading is left to the caller.
    private func applyLap(trackId: String, server: TimeInterval?) -> RecordSync {
        let action = RecordSync.decide(
            local: PersistenceManager.getBestTime(trackId: trackId),
            server: server,
            uploadedMs: PersistenceManager.uploadedLapMs(trackId: trackId),
            uploadedAt: PersistenceManager.lapUploadedAt(trackId: trackId)
        )
        if action == .wait {
            print("[GC] \(trackId) lap: server not caught up with our submission yet")
            return action
        }
        if let server { PersistenceManager.setUploadedLapMs(trackId: trackId, ms: Self.gcMs(server)) }
        switch action {
        case .adopt: PersistenceManager.forceSetBestTime(trackId: trackId, time: server!)
        case .clear: PersistenceManager.clearBestTime(trackId: trackId)
        case .wait, .keep, .upload: break
        }
        return action
    }

    private func applySector(trackId: String, sector i: Int, server: TimeInterval?) -> RecordSync {
        let action = RecordSync.decide(
            local: PersistenceManager.getBestSectorTimes(trackId: trackId)[i],
            server: server,
            uploadedMs: PersistenceManager.uploadedSectorMs(trackId: trackId, sector: i),
            uploadedAt: PersistenceManager.sectorUploadedAt(trackId: trackId, sector: i)
        )
        if action == .wait { return action }
        if let server { PersistenceManager.setUploadedSectorMs(trackId: trackId, sector: i, ms: Self.gcMs(server)) }
        switch action {
        case .adopt: PersistenceManager.forceSetBestSectorTime(trackId: trackId, sector: i, time: server!)
        case .clear: PersistenceManager.clearBestSectorTime(trackId: trackId, sector: i)
        case .wait, .keep, .upload: break
        }
        return action
    }

    /// Server-authoritative sector merge. Per-sector values from the phone:
    /// > 0 our server record, 0 confirmed no entry, < 0 load failed (untouched).
    func syncBestSectorTimes() async {
        guard isAuthenticated else { return }

        let gcData: [String: [Double]]
        do {
            let reply = try await sendMessageWithTimeout(["type": "syncBestSectorTimes"], timeout: Self.fullSyncTimeout)
            gcData = reply["bestSectorTimes"] as? [String: [Double]] ?? [:]
        } catch {
            return
        }

        for (trackId, gcSectors) in gcData where !TrackRegistry.isDevelopmentTrack(trackId) {
            let localTimes = PersistenceManager.getBestSectorTimes(trackId: trackId)
            var toUpload: [TimeInterval?] = [nil, nil, nil]

            for (i, raw) in gcSectors.prefix(3).enumerated() where raw >= 0 {
                if applySector(trackId: trackId, sector: i, server: raw > 0 ? raw : nil) == .upload {
                    toUpload[i] = localTimes[i]
                }
            }

            if toUpload.contains(where: { $0 != nil }) {
                try? await submitSectorTimes(trackId: trackId, times: toUpload)
            }
        }
    }

    struct SectorRecord {
        let sector: Int
        let playerName: String
        let time: TimeInterval
    }

    func submitLapTimeToSupabase(trackId: String, lapTime: TimeInterval) async throws {
        guard !TrackRegistry.isDevelopmentTrack(trackId) else { return }
        let lapTimeMs = Int(lapTime * 1000)
        _ = try await sendMessageWithTimeout(["type": "submitLapTimeToSupabase", "trackId": trackId, "lapTimeMs": lapTimeMs])
    }

    func loadChampionshipStandings(topCount: Int = 20) async throws -> (entries: [ChampionshipEntry], localPlayer: ChampionshipEntry?) {
        let reply = try await sendMessageWithTimeout(["type": "loadChampionship", "topCount": topCount])
        let entries = (reply["entries"] as? [[String: Any]] ?? []).compactMap { ChampionshipEntry.from($0) }
        var local: ChampionshipEntry?
        if let localDict = reply["localPlayer"] as? [String: Any] {
            local = ChampionshipEntry.from(localDict)
        }
        return (entries, local)
    }

    func loadChampionshipDetail(playerName: String) async throws -> ChampionshipDetail? {
        let reply = try await sendMessageWithTimeout(["type": "loadChampionshipDetail", "playerName": playerName])
        guard let detailDict = reply["detail"] as? [String: Any] else { return nil }
        return ChampionshipDetail.from(detailDict)
    }

    func loadSectorRecords(trackId: String) async -> [SectorRecord?] {
        #if DEBUG
        if Self.isDevTrack(trackId) {
            return Self.mockSectorRecords()
        }
        #endif
        do {
            let reply = try await sendMessageWithTimeout(["type": "loadSectorRecords", "trackId": trackId])
            let dicts = reply["records"] as? [[String: Any]] ?? []
            return dicts.enumerated().map { i, dict in
                guard let name = dict["playerName"] as? String,
                      let time = dict["time"] as? Double,
                      time >= 0 else { return nil }
                return SectorRecord(sector: i, playerName: name, time: time)
            }
        } catch {
            return [nil, nil, nil]
        }
    }

    /// The phone reads every board for a full sync; at the default 10 s the
    /// watch gave up first and never saw a server-side deletion.
    private static let fullSyncTimeout: TimeInterval = 60

    private func sendMessageWithTimeout(
        _ message: [String: Any],
        timeout: TimeInterval = 10
    ) async throws -> [String: Any] {
        try await WatchConnectivityManager.send(WCPayload(value: message), timeout: .seconds(timeout)).value
    }

    private var isRunningTests: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }

    #if DEBUG
    // MARK: - Dev Track Mock

    static func isDevTrack(_ trackId: String) -> Bool {
        TrackRegistry.isDevelopmentTrack(trackId)
    }

    static func isDevLeaderboard(_ leaderboardId: String) -> Bool {
        TrackRegistry.isDevelopmentLeaderboard(leaderboardId)
    }

    private static func mockLeaderboardData() -> LeaderboardData {
        let names = ["Max V.", "Lewis H.", "Charles L.", "Lando N.", "Carlos S.",
                     "Oscar P.", "George R.", "Fernando A.", "Pierre G.", "Yuki T."]
        let baseLapTime: TimeInterval = 82.0
        let entries = names.enumerated().map { i, name in
            LeaderboardEntry(
                rank: i + 1,
                playerName: name,
                lapTime: baseLapTime + Double(i) * 0.347,
                isLocalPlayer: i == 4
            )
        }
        let local = entries.first { $0.isLocalPlayer }
        return LeaderboardData(topEntries: entries, localPlayer: local, totalPlayerCount: 247)
    }

    private static func mockSectorTimes() -> [TimeInterval?] {
        [25.432, 28.891, 27.677]
    }

    private static func mockSectorRecords() -> [SectorRecord?] {
        [
            SectorRecord(sector: 0, playerName: "Max V.", time: 25.432),
            SectorRecord(sector: 1, playerName: "Lewis H.", time: 28.891),
            SectorRecord(sector: 2, playerName: "Charles L.", time: 27.677)
        ]
    }
    #endif
}

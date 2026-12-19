import GameKit

// Plain data, built inside task groups off the main actor.
nonisolated struct LeaderboardEntry: Identifiable, Sendable {
    let id = UUID()
    let rank: Int
    let playerName: String
    let lapTime: TimeInterval
    let isLocalPlayer: Bool

    var asDictionary: [String: Any] {
        ["rank": rank, "playerName": playerName, "lapTime": lapTime, "isLocalPlayer": isLocalPlayer]
    }

    static func from(_ dict: [String: Any]) -> LeaderboardEntry? {
        guard let rank = dict["rank"] as? Int,
              let name = dict["playerName"] as? String,
              let lap = dict["lapTime"] as? Double,
              let isLocal = dict["isLocalPlayer"] as? Bool else { return nil }
        return LeaderboardEntry(rank: rank, playerName: name, lapTime: lap, isLocalPlayer: isLocal)
    }
}

enum GCError: Error {
    case notAuthenticated
    case unknownTrack
}

/// A lap score Game Center accepted, so lists can refresh that track.
struct ScoreSubmission: Equatable {
    let trackId: String
    let lapTime: TimeInterval
    let id = UUID()
}

final class GameCenterManager: ObservableObject {
    static let shared = GameCenterManager()
    @Published private(set) var lastSubmission: ScoreSubmission?
    #if SCREENSHOTS
    @Published var isAuthenticated = true
    #else
    @Published var isAuthenticated = false
    #endif

    func authenticate() {
        // GameKit does not promise which thread calls this; only a Sendable
        // error message crosses to the main actor.
        GKLocalPlayer.local.authenticateHandler = { @Sendable _, error in
            let message = error?.localizedDescription
            Task { @MainActor in GameCenterManager.shared.authenticationChanged(error: message) }
        }
    }

    private func authenticationChanged(error: String?) {
        if let error {
            print("[GC] auth error: \(error)")
        }
        let authed = GKLocalPlayer.local.isAuthenticated
        let playerID = GKLocalPlayer.local.gamePlayerID
        print("[GC] authenticated: \(authed), player: \(GKLocalPlayer.local.displayName), id: \(playerID)")
        isAuthenticated = authed
        PhoneConnectivityManager.shared.sendAuthStatus(authed, playerID: playerID)
    }

    func submitScore(trackId: String, lapTime: TimeInterval) async throws {
        guard !TrackRegistry.isDevelopmentTrack(trackId) else { return }
        guard isAuthenticated else {
            print("[GC] submitScore skipped — not authenticated")
            throw GCError.notAuthenticated
        }
        guard let leaderboardId = TrackRegistry.track(byId: trackId)?.leaderboardId else {
            print("[GC] submitScore skipped — unknown trackId: \(trackId)")
            throw GCError.unknownTrack
        }
        // Boards enforce scoreRangeStart 15000ms; a 0 here is a phantom GameKit
        // "no entry" score that leaked through a sync — never submit it.
        guard lapTime >= 15 else {
            print("[GC] submitScore skipped — invalid lapTime \(lapTime) for \(trackId)")
            return
        }
        let score = Int(lapTime * 1000)
        print("[GC] submitting score \(score) to \(leaderboardId)")
        try await GKLeaderboard.submitScore(score, context: 0, player: GKLocalPlayer.local, leaderboardIDs: [leaderboardId])
        print("[GC] score submitted OK: \(score) -> \(leaderboardId)")
        lastSubmission = ScoreSubmission(trackId: trackId, lapTime: lapTime)
    }

    func submitSectorTimes(trackId: String, times: [TimeInterval?]) async throws {
        guard !TrackRegistry.isDevelopmentTrack(trackId) else { return }
        guard isAuthenticated else {
            print("[GC] submitSectorTimes skipped — not authenticated")
            throw GCError.notAuthenticated
        }
        for (i, time) in times.enumerated() {
            guard let t = time, t > 0 else { continue }
            let leaderboardId = LeaderboardIDs.sector(trackId, i)
            let score = Int(t * 1000)
            try await GKLeaderboard.submitScore(score, context: 0, player: GKLocalPlayer.local, leaderboardIDs: [leaderboardId])
            print("[GC] sector submitted OK: \(score) -> \(leaderboardId)")
        }
    }

    func loadLeaderboard(leaderboardId: String, topCount: Int) async -> [String: Any] {
        #if SCREENSHOTS
        return ScreenshotMode.leaderboard(id: leaderboardId, topCount: topCount)
        #else
        guard !TrackRegistry.isDevelopmentLeaderboard(leaderboardId) else {
            return ["entries": [], "localPlayer": NSNull(), "error": true]
        }
        // "error": true distinguishes "couldn't load" from a genuinely empty board —
        // the watch needs that to decide whether a first-ever record is the fastest.
        guard isAuthenticated else {
            print("[GC] loadLeaderboard skipped — not authenticated")
            return ["entries": [], "localPlayer": NSNull(), "error": true]
        }
        do {
            let leaderboards = try await GKLeaderboard.loadLeaderboards(IDs: [leaderboardId])
            guard let lb = leaderboards.first else {
                print("[GC] loadLeaderboard — no leaderboard found for \(leaderboardId)")
                return ["entries": [], "localPlayer": NSNull(), "error": true]
            }
            let (localEntry, entries, totalCount) = try await lb.loadEntries(for: .global, timeScope: .allTime, range: NSRange(1...topCount))
            print("[GC] loaded \(leaderboardId): \(entries.count) entries, total=\(totalCount), local=\(localEntry != nil)")
            let topEntries: [[String: Any]] = entries.map { entry in
                LeaderboardEntry(
                    rank: entry.rank,
                    playerName: entry.player.displayName,
                    lapTime: TimeInterval(entry.score) / 1000.0,
                    isLocalPlayer: entry.player == GKLocalPlayer.local
                ).asDictionary
            }
            // score 0 is GameKit's phantom localPlayerEntry for "no submission yet".
            let local: [String: Any]? = localEntry.flatMap {
                guard $0.score > 0 else { return nil }
                return LeaderboardEntry(
                    rank: $0.rank,
                    playerName: $0.player.displayName,
                    lapTime: TimeInterval($0.score) / 1000.0,
                    isLocalPlayer: true
                ).asDictionary
            }
            return ["entries": topEntries, "localPlayer": local as Any, "totalCount": totalCount]
        } catch {
            print("[GC] loadLeaderboard FAILED \(leaderboardId): \(error)")
            return ["entries": [], "localPlayer": NSNull(), "error": true]
        }
        #endif
    }

    func loadGlobalBestSectorTimes(trackId: String) async -> [Double] {
        guard !TrackRegistry.isDevelopmentTrack(trackId) else { return [-1, -1, -1] }
        guard isAuthenticated else { return [-1, -1, -1] }
        var result: [Double] = [-1, -1, -1]
        for i in 0..<3 {
            let leaderboardId = LeaderboardIDs.sector(trackId, i)
            do {
                let leaderboards = try await GKLeaderboard.loadLeaderboards(IDs: [leaderboardId])
                guard let lb = leaderboards.first else {
                    print("[GC] sector leaderboard not found: \(leaderboardId)")
                    continue
                }
                let (_, entries, _) = try await lb.loadEntries(for: .global, timeScope: .allTime, range: NSRange(1...1))
                if let top = entries.first {
                    result[i] = Double(top.score) / 1000.0
                } else {
                    // 0 = board confirmed empty (loaded OK, no entries); -1 = load failed.
                    // The watch turns 0 into "any time is the global fastest" (purple).
                    result[i] = 0
                }
            } catch {
                print("[GC] sector load FAILED \(leaderboardId): \(error)")
                continue
            }
        }
        return result
    }

    /// Per-sector values: > 0 our record, 0 confirmed no entry (loaded OK),
    /// -1 load failed. The watch needs the empty/failed distinction so a
    /// server-side deletion can be told apart from a transient error.
    func loadMyBestSectorTimes() async -> [String: [Double]] {
        guard isAuthenticated else { return [:] }
        let tracks = TrackRegistry.competitiveTracks
        let scores = await Self.loadLocalScores(tracks.flatMap { meta in
            (0..<3).map { LeaderboardIDs.sector(meta.id, $0) }
        })
        var result: [String: [Double]] = [:]
        for meta in tracks {
            result[meta.id] = (0..<3).map { scores[LeaderboardIDs.sector(meta.id, $0)] ?? -1 }
        }
        return result
    }

    /// times: our real server records. noEntry: tracks confirmed to have no
    /// entry for us (loaded OK). Tracks in neither failed to load — the watch
    /// leaves those untouched.
    func loadMyBestTimes() async -> (times: [String: Double], noEntry: [String]) {
        guard isAuthenticated else { return ([:], []) }
        let tracks = TrackRegistry.competitiveTracks
        let scores = await Self.loadLocalScores(tracks.map(\.leaderboardId))
        var result: [String: Double] = [:]
        var noEntry: [String] = []
        for meta in tracks {
            guard let score = scores[meta.leaderboardId] else { continue }
            if score > 0 {
                result[meta.id] = score
            } else {
                noEntry.append(meta.id)
            }
        }
        return (result, noEntry)
    }

    /// The local player's score in seconds on each board, 0 when they have no
    /// entry; a board that failed to load is missing from the result. Boards
    /// load several at a time: the watch waits a limited time for the whole
    /// answer, and one board after another took longer than that.
    private nonisolated static func loadLocalScores(_ leaderboardIDs: [String]) async -> [String: Double] {
        let maxConcurrent = 8
        return await withTaskGroup(of: (String, Double?).self) { group in
            var pending = leaderboardIDs[...]
            func addNext() {
                guard let id = pending.popFirst() else { return }
                group.addTask { (id, await localScore(leaderboardID: id)) }
            }
            for _ in 0..<maxConcurrent { addNext() }
            var scores: [String: Double] = [:]
            for await (id, score) in group {
                if let score { scores[id] = score }
                addNext()
            }
            return scores
        }
    }

    private nonisolated static func localScore(leaderboardID: String) async -> Double? {
        do {
            guard let lb = try await GKLeaderboard.loadLeaderboards(IDs: [leaderboardID]).first else { return nil }
            let (localEntry, _, _) = try await lb.loadEntries(for: .global, timeScope: .allTime, range: NSRange(1...1))
            if let entry = localEntry, entry.score > 0 {
                return Double(entry.score) / 1000.0
            }
            return 0
        } catch {
            print("[GC] local score load FAILED \(leaderboardID): \(error)")
            return nil
        }
    }

    private static let f1Points = [25, 18, 15, 12, 10, 8, 6, 4, 2, 1]

    struct ChampionshipResult {
        let standings: [ChampionshipStanding]
        let localPlayer: ChampionshipStanding?
    }

    struct ChampionshipStanding {
        let playerName: String
        let totalPoints: Int
        let tracksEntered: Int
        let isLocalPlayer: Bool
        let trackResults: [TrackResult]

        struct TrackResult {
            let trackId: String
            let trackName: String
            let flag: String
            let rank: Int
            let points: Int
        }
    }

    /// Calculate championship standings locally from GC leaderboard data.
    /// Fetches top 10 from each track, aggregates by displayName, returns sorted standings.
    func calculateChampionship(topPerTrack: Int = 10) async -> ChampionshipResult {
        guard isAuthenticated else { return ChampionshipResult(standings: [], localPlayer: nil) }

        let allLeaderboardIDs = TrackRegistry.championshipTracks.map { $0.leaderboardId }
        let trackByLeaderboard = Dictionary(uniqueKeysWithValues: TrackRegistry.championshipTracks.map { ($0.leaderboardId, $0) })
        #if SCREENSHOTS
        let localName = ScreenshotMode.data.localPlayer
        #else
        let localName = GKLocalPlayer.local.displayName
        #endif

        // playerName -> [TrackResult]
        var playerTracks: [String: [ChampionshipStanding.TrackResult]] = [:]

        #if SCREENSHOTS
        for meta in trackByLeaderboard.values {
            for entry in ScreenshotMode.entries(trackId: meta.id).prefix(topPerTrack) {
                playerTracks[entry.playerName, default: []].append(ChampionshipStanding.TrackResult(
                    trackId: meta.id, trackName: meta.displayName, flag: meta.flag,
                    rank: entry.rank, points: Self.f1Points[entry.rank - 1]
                ))
            }
        }
        #else
        for (leaderboardID, entries) in await Self.loadTopEntries(allLeaderboardIDs, count: topPerTrack) {
            guard let meta = trackByLeaderboard[leaderboardID] else { continue }
            for entry in entries {
                let pts = entry.rank <= Self.f1Points.count ? Self.f1Points[entry.rank - 1] : 0
                playerTracks[entry.playerName, default: []].append(ChampionshipStanding.TrackResult(
                    trackId: meta.id,
                    trackName: meta.displayName,
                    flag: meta.flag,
                    rank: entry.rank,
                    points: pts
                ))
            }
        }
        #endif

        let standings = playerTracks.map { (name, tracks) in
            ChampionshipStanding(
                playerName: name,
                totalPoints: tracks.reduce(0) { $0 + $1.points },
                tracksEntered: tracks.count,
                isLocalPlayer: name == localName,
                trackResults: tracks.sorted { $0.points > $1.points }
            )
        }.sorted { $0.totalPoints > $1.totalPoints }

        let localPlayer = standings.first { $0.isLocalPlayer }
        return ChampionshipResult(standings: standings, localPlayer: localPlayer)
    }

    /// The top entries of each board, several boards at a time: one after
    /// another took a network round trip per track. A board that failed to
    /// load is missing from the result.
    private nonisolated static func loadTopEntries(
        _ leaderboardIDs: [String], count: Int
    ) async -> [String: [(playerName: String, rank: Int)]] {
        let maxConcurrent = 8
        return await withTaskGroup(of: (String, [(playerName: String, rank: Int)]?).self) { group in
            var pending = leaderboardIDs[...]
            func addNext() {
                guard let id = pending.popFirst() else { return }
                group.addTask {
                    do {
                        guard let lb = try await GKLeaderboard.loadLeaderboards(IDs: [id]).first else { return (id, nil) }
                        let (_, entries, _) = try await lb.loadEntries(for: .global, timeScope: .allTime, range: NSRange(1...count))
                        return (id, entries.map { ($0.player.displayName, $0.rank) })
                    } catch {
                        print("[GC] championship load FAILED \(id): \(error)")
                        return (id, nil)
                    }
                }
            }
            for _ in 0..<maxConcurrent { addNext() }
            var result: [String: [(playerName: String, rank: Int)]] = [:]
            for await (id, entries) in group {
                if let entries { result[id] = entries }
                addNext()
            }
            return result
        }
    }

    struct SectorRecord {
        let sector: Int
        let playerName: String
        let time: TimeInterval
    }

    func loadSectorRecords(trackId: String) async -> [SectorRecord?] {
        #if SCREENSHOTS
        return ScreenshotMode.sectorRecords(trackId: trackId)
        #else
        guard !TrackRegistry.isDevelopmentTrack(trackId) else { return [nil, nil, nil] }
        guard isAuthenticated else { return [nil, nil, nil] }
        var result: [SectorRecord?] = [nil, nil, nil]
        for i in 0..<3 {
            let leaderboardId = LeaderboardIDs.sector(trackId, i)
            do {
                let leaderboards = try await GKLeaderboard.loadLeaderboards(IDs: [leaderboardId])
                guard let lb = leaderboards.first else { continue }
                let (_, entries, _) = try await lb.loadEntries(for: .global, timeScope: .allTime, range: NSRange(1...1))
                if let top = entries.first {
                    result[i] = SectorRecord(
                        sector: i,
                        playerName: top.player.displayName,
                        time: Double(top.score) / 1000.0
                    )
                }
            } catch {
                print("[GC] sector record load FAILED \(leaderboardId): \(error)")
                continue
            }
        }
        return result
        #endif
    }
}

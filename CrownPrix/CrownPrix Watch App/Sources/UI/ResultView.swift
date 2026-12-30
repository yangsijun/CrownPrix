import SwiftUI

struct ResultView: View {
    let data: RaceCompletionData
    /// This lap's score submission; the board is read once it ends.
    var pendingSubmission: Task<Void, Never>? = nil
    var onRetry: () -> Void
    var onBackToTracks: () -> Void
    var onShowLeaderboard: (() -> Void)? = nil

    @State private var savedRecord = false
    @State private var globalBestTime: TimeInterval?
    @State private var isGlobalFastest = false
    @State private var myRank: Int?
    @State private var playerCount = 0

    private var previousBest: TimeInterval? { data.previousBestLapTime }

    init(data: RaceCompletionData, pendingSubmission: Task<Void, Never>? = nil, onRetry: @escaping () -> Void, onBackToTracks: @escaping () -> Void, onShowLeaderboard: (() -> Void)? = nil, previewGlobalBest: TimeInterval? = nil) {
        self.data = data
        self.pendingSubmission = pendingSubmission
        self.onRetry = onRetry
        self.onBackToTracks = onBackToTracks
        self.onShowLeaderboard = onShowLeaderboard
        _globalBestTime = State(initialValue: previewGlobalBest)
        _isGlobalFastest = State(initialValue: previewGlobalBest.map { data.lapTime <= $0 } ?? false)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                VStack(spacing: 10) {
                    titleSection
                    
                    Text(TimeFormatter.format(data.lapTime))
                        .font(.system(.title2, design: .monospaced, weight: .bold))
                    
                    sectorTimesSection
                    recordSection
                }

                VStack(spacing: 10) {
                    Button("Retry", action: onRetry)
                        .buttonStyle(.borderedProminent)
                        .tint(.red)
                    
                    Button("Tracks", action: onBackToTracks)
                        .buttonStyle(.bordered)

                    #if DEBUG
                    let canShowLeaderboard = GameCenterManager.shared.isAuthenticated || TrackRegistry.isDevelopmentTrack(data.trackId)
                    #else
                    let canShowLeaderboard = GameCenterManager.shared.isAuthenticated
                    #endif
                    if canShowLeaderboard, let onShowLeaderboard {
                        Button("Rankings", action: onShowLeaderboard)
                            .buttonStyle(.bordered)
                    }
                }
            }
        }
        .task {
            if !savedRecord {
                PersistenceManager.saveBestTime(trackId: data.trackId, time: data.lapTime)
                savedRecord = true
            }
            await loadGlobalBest()
        }
    }
    
    @ViewBuilder
    private var titleSection: some View {
        let isPersonalBest = previousBest == nil || data.lapTime <= previousBest!

        Group {
            if isGlobalFastest {
                Text("FASTEST LAP!!")
                    .foregroundStyle(Color(red: 0.7, green: 0.3, blue: 1.0))
            } else if isPersonalBest {
                Text("NEW RECORD!")
                    .foregroundStyle(.green)
            } else {
                Text("FINISH")
                    .foregroundStyle(.yellow)
            }
        }
        .font(.system(.headline, design: .rounded, weight: .bold))
    }

    @ViewBuilder
    private var recordSection: some View {
        VStack(spacing: 4) {
            if let rank = myRank {
                Text(playerCount > 0 ? "P\(rank) of \(playerCount)" : "P\(rank)")
                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                    .foregroundStyle(TrackSelectView.rankColor(for: rank))
            }

            if let globalBest = globalBestTime {
                HStack(spacing: 4) {
                    Text("P1: \(TimeFormatter.format(globalBest))")
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(.secondary)
                    let gap = Double(Int(data.lapTime * 1000) - Int((globalBest * 1000).rounded())) / 1000.0
                    Text(String(format: "%+.3f", gap))
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(gap < 0 ? .green : .red)
                }
            }

            if let best = previousBest {
                HStack(spacing: 4) {
                    Text("Best: \(TimeFormatter.format(best))")
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(.secondary)
                    let delta = data.lapTime - best
                    Text(String(format: "%+.3f", delta))
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(delta < 0 ? .green : .red)
                }
            }
        }
    }

    @ViewBuilder
    private var sectorTimesSection: some View {
        HStack(spacing: 4) {
            ForEach(0..<3, id: \.self) { i in
                let time = data.sectorTimes[i]
                let color = data.sectorColors[i]
                VStack(spacing: 2) {
                    Text("S\(i + 1)")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundStyle(.black)
                    Text(formatSectorTime(time))
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(.black)
                }
                .padding(.horizontal, 5)
                .padding(.vertical, 3)
                .background(color.swiftUIColor.opacity(0.85))
                .clipShape(RoundedRectangle(cornerRadius: 4))
            }
        }
    }

    private func formatSectorTime(_ time: TimeInterval?) -> String {
        guard let time else { return "--.---" }
        let totalMillis = Int(time * 1000)
        let secs = (totalMillis % 60000) / 1000
        let millis = totalMillis % 1000
        return String(format: "%02d.%03d", secs, millis)
    }

    private func loadGlobalBest() async {
        guard let track = TrackRegistry.track(byId: data.trackId) else { return }
        // No local isAuthenticated gate: the watch's auth flag can lag the
        // phone's, and the phone already reports failures via WCError.loadFailed.
        // This read used to race our own submission and gave up for good
        // after four tries over six seconds, so P1 could never appear. The rankings screen, which waits for the
        // submission first, showed it at once. Wait the same way (capped, as
        // a slow reply can take minutes), then keep trying for about a minute.
        await withTaskGroup(of: Void.self) { group in
            group.addTask { await pendingSubmission?.value }
            group.addTask { try? await Task.sleep(for: .seconds(8)) }
            await group.next()
            group.cancelAll()
        }
        let delays: [Duration] = [.seconds(1), .seconds(2), .seconds(3), .seconds(5), .seconds(8), .seconds(12), .seconds(15), .seconds(15)]
        for attempt in 0...delays.count {
            if attempt > 0 {
                try? await Task.sleep(for: delays[attempt - 1])
                if Task.isCancelled { return }
            }
            guard let lb = try? await GameCenterManager.shared.loadLeaderboard(
                leaderboardId: track.leaderboardId, topCount: 1
            ) else { continue }
            // Show P1 from the first answer, but keep reading until the board
            // holds this lap (or a faster one of ours): until then the rank
            // is the old one, or missing on a first lap.
            let p1 = lb.topEntries.first
            globalBestTime = p1?.lapTime
            isGlobalFastest = data.isFastestLap(p1: p1)
            let caughtUp = (lb.localPlayer?.lapTime ?? .infinity) <= data.lapTime
            print("[Result] \(data.trackId) lap=\(data.lapTime) p1=\(p1.map { "\($0.lapTime) own=\($0.isLocalPlayer)" } ?? "empty") rank=\(lb.localPlayer.map { "\($0.rank)" } ?? "nil") caughtUp=\(caughtUp) fastest=\(isGlobalFastest)")
            if caughtUp, let rank = lb.localPlayer?.rank {
                myRank = rank
                playerCount = lb.totalPlayerCount
                PersistenceManager.setCachedRank(rank, trackId: data.trackId)
                return
            }
        }
    }
}

extension SectorColor {
    var swiftUIColor: Color {
        switch self {
        case .white:  return Color(white: 0.5)
        case .yellow: return .yellow
        case .green:  return .green
        case .purple: return Color(red: 0.7, green: 0.3, blue: 1.0)
        }
    }
}

#Preview("World Record") {
    ResultView(
        data: RaceCompletionData(
            trackId: "preview_wr",
            lapTime: 78.123,
            sectorTimes: [23.456, 26.789, 27.878],
            sectorColors: [.purple, .purple, .green],
            previousBestLapTime: 80.500
        ),
        onRetry: {},
        onBackToTracks: {},
        previewGlobalBest: 79.000
    )
}

#Preview("New Record") {
    ResultView(
        data: RaceCompletionData(
            trackId: "preview_nr",
            lapTime: 83.456,
            sectorTimes: [25.432, 28.100, 29.924],
            sectorColors: [.green, .purple, .yellow],
            previousBestLapTime: 84.000
        ),
        onRetry: {},
        onBackToTracks: {},
        previewGlobalBest: 80.000
    )
}

#Preview("Not Beaten") {
    ResultView(
        data: RaceCompletionData(
            trackId: "preview_nb",
            lapTime: 83.456,
            sectorTimes: [25.432, 28.891, 29.133],
            sectorColors: [.yellow, .green, .yellow],
            previousBestLapTime: 80.000
        ),
        onRetry: {},
        onBackToTracks: {},
        previewGlobalBest: 78.500
    )
}

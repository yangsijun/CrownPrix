import SwiftUI

struct TrackSelectView: View {
    var onTrackSelected: (TrackMetadata) -> Void
    var onBack: (() -> Void)? = nil
    /// The race just finished, if the player came here from its result:
    /// when that lap cannot be placed at once, its rank is read again after
    /// its score submission ends.
    var pendingSubmission: Task<Void, Never>? = nil
    var submittedTrackId: String? = nil
    var submittedLapTime: TimeInterval? = nil

    private let tracks = TrackRegistry.allTracks
    @State private var trackDataCache: [String: TrackData] = [:]
    /// The track whose card is pushed over the list.
    @State private var detailTrackId: String?
    @State private var recentTrackIds = PersistenceManager.recentTrackIds()
    @State private var bestTimes: [String: TimeInterval] = [:]
    @State private var localRanks: [String: Int] = PersistenceManager.cachedRanks()
    @State private var carColor = CarStyle.active.body
    @State private var showingPro = false
    @ObservedObject private var pro = ProStore.shared

    var body: some View {
        List {
            if !recentTracks.isEmpty {
                Section("Recent") {
                    ForEach(recentTracks) { trackRow($0) }
                }
            }
            Section("Championship") {
                ForEach(TrackRegistry.championshipTracks) { trackRow($0) }
            }
            Section("Pro") {
                ForEach(tracks.filter(\.isPro)) { trackRow($0) }
            }
            #if DEBUG
            Section("Development") {
                ForEach(tracks.filter { TrackRegistry.isDevelopmentTrack($0.id) }) { trackRow($0) }
            }
            #endif
        }
        .navigationTitle("Circuits")
        .navigationDestination(item: $detailTrackId) { id in
            if let metadata = TrackRegistry.track(byId: id) {
                trackDetail(metadata)
            }
        }
        .onAppear {
            recentTrackIds = PersistenceManager.recentTrackIds()
            loadAllTrackData()
            loadLocalBestTimes()
        }
        .task { await syncFromGameCenter() }
        .task { await loadRanks() }
        .toolbar {
            if let onBack {
                ToolbarItem(placement: .cancellationAction) {
                    Button(action: onBack) { Image(systemName: "chevron.backward") }
                }
            }
        }
        .sheet(isPresented: $showingPro) {
            NavigationStack { ProView() }
        }
        .onChange(of: pro.isPro) { _, unlocked in
            if unlocked { showingPro = false }
        }
    }

    private var recentTracks: [TrackMetadata] {
        recentTrackIds.compactMap { TrackRegistry.track(byId: $0) }
    }

    private func trackRow(_ metadata: TrackMetadata) -> some View {
        Button { detailTrackId = metadata.id } label: {
            HStack(spacing: 8) {
                Group {
                    if let data = trackDataCache[metadata.id] {
                        trackOutline(data, box: 32)
                    } else {
                        Color.clear
                    }
                }
                .frame(width: 32, height: 32)

                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 3) {
                        Text("\(metadata.flag) \(metadata.displayName)")
                            .font(.system(.body, weight: .semibold))
                            .lineLimit(1)
                        if metadata.isPro {
                            Image(systemName: isLocked(metadata) ? "lock.fill" : "crown.fill")
                                .font(.caption2)
                                .foregroundStyle(.red)
                        }
                    }
                    HStack(spacing: 8) {
                        if let best = bestTimes[metadata.id] {
                            Text(TimeFormatter.format(best))
                                .foregroundStyle(.yellow)
                            if let rank = localRanks[metadata.id] {
                                Text("P\(rank)")
                                    .foregroundStyle(Self.rankColor(for: rank))
                            }
                        } else {
                            Text("—")
                                .foregroundStyle(.tertiary)
                        }
                    }
                    .font(.system(.caption2, design: .monospaced))
                    .lineLimit(1)
                }
            }
        }
    }

    private func trackDetail(_ metadata: TrackMetadata) -> some View {
        trackCard(metadata)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        if isLocked(metadata) {
                            showingPro = true
                        } else {
                            onTrackSelected(metadata)
                        }
                    } label: {
                        if isLocked(metadata) {
                            Image(systemName: "lock.fill")
                                .foregroundStyle(.red)
                        } else {
                            Text("RACE")
                                .foregroundStyle(.red)
                                .bold()
                        }
                    }
                }
            }
    }

    private func isLocked(_ metadata: TrackMetadata) -> Bool {
        metadata.isPro && !pro.isPro
    }

    @ViewBuilder
    private func trackCard(_ metadata: TrackMetadata) -> some View {
        VStack(spacing: 8) {
            if let data = trackDataCache[metadata.id] {
                trackOutline(data, box: 80)
                    .frame(width: 70, height: 70)
            } else {
                Color.clear.frame(width: 70, height: 70)
            }
            
            VStack(spacing: 4) {
                MarqueeText(text: metadata.displayName, font: .system(.body, weight: .semibold))
                    .padding(.horizontal)
                
                HStack(spacing: 3) {
                    Text("\(metadata.flag)\(metadata.country)")
                    if metadata.isPro {
                        Image(systemName: isLocked(metadata) ? "lock.fill" : "crown.fill")
                            .foregroundStyle(.red)
                    }
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
                
                if let best = bestTimes[metadata.id] {
                    Text(TimeFormatter.format(best))
                        .font(.system(.footnote, design: .monospaced))
                        .foregroundStyle(.yellow)
                    if let rank = localRanks[metadata.id] {
                        Text("P\(rank)")
                            .font(.system(.caption2, design: .monospaced))
                            .foregroundStyle(Self.rankColor(for: rank))
                    }
                } else {
                    Text("—")
                        .font(.footnote)
                        .foregroundStyle(.tertiary)
                }
            }
        }
    }

    /// Outline drawn to fit a `box`-point square, with the start arrow.
    private func trackOutline(_ data: TrackData, box: CGFloat) -> some View {
        let points = data.points
        let step = max(1, points.count / 80)
        let sampled = stride(from: 0, to: points.count, by: step).map { points[$0] }

        guard let minX = sampled.map(\.x).min(),
              let maxX = sampled.map(\.x).max(),
              let minY = sampled.map(\.y).min(),
              let maxY = sampled.map(\.y).max() else {
            return AnyView(EmptyView())
        }

        let bboxW = maxX - minX
        let bboxH = maxY - minY
        let fit = box * 0.95
        let scale = min(fit / max(bboxW, 1), fit / max(bboxH, 1))
        let cx = (minX + maxX) / 2
        let cy = (minY + maxY) / 2

        func project(_ pt: TrackPoint) -> CGPoint {
            CGPoint(x: (pt.x - cx) * scale + box / 2, y: box / 2 - (pt.y - cy) * scale)
        }

        let startPos = project(points[0])
        let arrowTarget = project(points[min(10, points.count - 1)])
        let dx = arrowTarget.x - startPos.x
        let dy = arrowTarget.y - startPos.y
        let len = sqrt(dx * dx + dy * dy)
        let nx = len > 0 ? dx / len : 1
        let ny = len > 0 ? dy / len : 0
        let k = max(box / 80, 0.6)
        let arrowLen: CGFloat = 6 * k
        let arrowWidth: CGFloat = 3 * k

        let tipX = startPos.x + nx * arrowLen
        let tipY = startPos.y + ny * arrowLen
        let leftX = startPos.x - ny * arrowWidth
        let leftY = startPos.y + nx * arrowWidth
        let rightX = startPos.x + ny * arrowWidth
        let rightY = startPos.y - nx * arrowWidth

        return AnyView(
            ZStack {
                Path { path in
                    for (i, pt) in sampled.enumerated() {
                        let p = project(pt)
                        if i == 0 { path.move(to: p) }
                        else { path.addLine(to: p) }
                    }
                    path.closeSubpath()
                }
                .stroke(Color.gray, lineWidth: box < 50 ? 1.2 : 1.5)

                Path { path in
                    path.move(to: CGPoint(x: tipX, y: tipY))
                    path.addLine(to: CGPoint(x: leftX, y: leftY))
                    path.addLine(to: CGPoint(x: rightX, y: rightY))
                    path.closeSubpath()
                }
                .fill(carColor.swiftUIColor)

                Circle()
                    .fill(carColor.swiftUIColor)
                    .frame(width: 4 * k, height: 4 * k)
                    .position(startPos)
            }
        )
    }

    private func loadAllTrackData() {
        for metadata in tracks {
            if let data = try? TrackLoader.loadTrackData(trackId: metadata.id) {
                trackDataCache[metadata.id] = data
            }
        }
    }

    private func loadLocalBestTimes() {
        bestTimes = PersistenceManager.getAllBestTimes()
    }

    private func syncFromGameCenter() async {
        await GameCenterManager.shared.syncBestTimes()
        await GameCenterManager.shared.syncBestSectorTimes()
        loadLocalBestTimes()
    }

    private func loadRanks() async {
        #if DEBUG
        let isAuthed = GameCenterManager.shared.isAuthenticated
        guard isAuthed || tracks.contains(where: { GameCenterManager.isDevTrack($0.id) }) else { return }
        #else
        guard GameCenterManager.shared.isAuthenticated else { return }
        #endif
        // Each track updates as soon as its answer arrives; the cached rank
        // stays on screen until then.
        await withTaskGroup(of: Void.self) { group in
            for meta in tracks where meta.id != submittedTrackId {
                group.addTask { await refreshRank(meta) }
            }
            if let trackId = submittedTrackId, let meta = tracks.first(where: { $0.id == trackId }) {
                let submission = pendingSubmission
                let lapTime = submittedLapTime
                group.addTask { await refreshRank(meta, expecting: lapTime, after: submission) }
            }
        }
    }

    /// Waits between reads of a board that has not caught up with a just
    /// submitted score: Game Center can take well over the 6 s the old four
    /// tries covered, about a minute in all here.
    static let catchUpDelays: [Duration] = [.seconds(2), .seconds(3), .seconds(5), .seconds(8), .seconds(12), .seconds(15), .seconds(15)]

    /// Reads the player's rank on one board. With `lapTime`, keeps reading
    /// while Game Center has not caught up with that score yet, and keeps the
    /// cached rank on screen until it has.
    private func refreshRank(_ meta: TrackMetadata, expecting lapTime: TimeInterval? = nil, after submission: Task<Void, Never>? = nil) async {
        let delays = lapTime == nil ? [] : Self.catchUpDelays
        for attempt in 0...delays.count {
            if attempt == 1 {
                // Capped, as a slow reply can take minutes.
                await withTaskGroup(of: Void.self) { group in
                    group.addTask { await submission?.value }
                    group.addTask { try? await Task.sleep(for: .seconds(8)) }
                    await group.next()
                    group.cancelAll()
                }
            }
            if attempt > 0 {
                try? await Task.sleep(for: delays[attempt - 1])
                if Task.isCancelled { return }
            }
            // A failed load keeps the cached rank rather than blanking it.
            let depth = lapTime == nil ? 1 : LeaderboardData.placementDepth
            guard let data = try? await GameCenterManager.shared
                .loadLeaderboard(leaderboardId: meta.leaderboardId, topCount: depth) else { continue }
            // A new lap is placed among the other players' times, which needs
            // no wait for Game Center to show it.
            let placement = lapTime.flatMap { data.placement(of: $0, fetched: depth) }
            let caughtUp = lapTime == nil || placement != nil
            // A stale answer would replace the cached rank with the old one,
            // or remove it on a first lap.
            if caughtUp || attempt == delays.count {
                let rank = placement?.rank ?? data.localPlayer?.rank
                localRanks[meta.id] = rank
                PersistenceManager.setCachedRank(rank, trackId: meta.id)
            }
            if caughtUp { return }
        }
    }

    static func rankColor(for rank: Int) -> Color {
        switch rank {
        case 1: return Color(red: 0.7, green: 0.3, blue: 1.0)
        case 2, 3: return .green
        case 4...10: return .yellow
        default: return .secondary
        }
    }
}

#Preview {
    TrackSelectView(onTrackSelected: { _ in })
}

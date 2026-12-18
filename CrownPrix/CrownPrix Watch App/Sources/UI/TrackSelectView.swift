import SwiftUI

struct TrackSelectView: View {
    var onTrackSelected: (TrackMetadata) -> Void
    var onBack: (() -> Void)? = nil
    var initialTrackId: String? = nil
    /// The race just finished, if the player came here from its result:
    /// that track's rank is read only after its score submission ends.
    var pendingSubmission: Task<Void, Never>? = nil
    var submittedTrackId: String? = nil
    var submittedLapTime: TimeInterval? = nil

    private let tracks = TrackRegistry.allTracks
    @State private var trackDataCache: [String: TrackData] = [:]
    @State private var selectedTrackId: String?
    @State private var bestTimes: [String: TimeInterval] = [:]
    @State private var localRanks: [String: Int] = PersistenceManager.cachedRanks()
    @State private var carColor = CarStyle.active.body
    @State private var showingPro = false
    @ObservedObject private var pro = ProStore.shared

    var body: some View {
        TabView(selection: $selectedTrackId) {
            ForEach(tracks) { metadata in
                trackCard(metadata)
                    .tag(Optional(metadata.id))
            }
        }
        .tabViewStyle(.verticalPage)
        .onAppear {
            if selectedTrackId == nil { selectedTrackId = initialTrackId ?? tracks.first?.id }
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
            ToolbarItem(placement: .confirmationAction) {
                Button {
                    if let id = selectedTrackId, let meta = TrackRegistry.track(byId: id) {
                        if isLocked(meta) {
                            showingPro = true
                        } else {
                            onTrackSelected(meta)
                        }
                    }
                } label: {
                    if let id = selectedTrackId, let meta = TrackRegistry.track(byId: id), isLocked(meta) {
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
        .sheet(isPresented: $showingPro) {
            NavigationStack { ProView() }
        }
        .onChange(of: pro.isPro) { _, unlocked in
            if unlocked { showingPro = false }
        }
    }

    private func isLocked(_ metadata: TrackMetadata) -> Bool {
        metadata.isPro && !pro.isPro
    }

    @ViewBuilder
    private func trackCard(_ metadata: TrackMetadata) -> some View {
        VStack(spacing: 8) {
            if let data = trackDataCache[metadata.id] {
                trackOutline(data)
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
                            .foregroundStyle(rankColor(for: rank))
                    }
                } else {
                    Text("—")
                        .font(.footnote)
                        .foregroundStyle(.tertiary)
                }
            }
        }
    }

    private func trackOutline(_ data: TrackData) -> some View {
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
        let scale = min(76 / max(bboxW, 1), 76 / max(bboxH, 1))
        let cx = (minX + maxX) / 2
        let cy = (minY + maxY) / 2

        func project(_ pt: TrackPoint) -> CGPoint {
            CGPoint(x: (pt.x - cx) * scale + 40, y: 40 - (pt.y - cy) * scale)
        }

        let startPos = project(points[0])
        let arrowTarget = project(points[min(10, points.count - 1)])
        let dx = arrowTarget.x - startPos.x
        let dy = arrowTarget.y - startPos.y
        let len = sqrt(dx * dx + dy * dy)
        let nx = len > 0 ? dx / len : 1
        let ny = len > 0 ? dy / len : 0
        let arrowLen: CGFloat = 6
        let arrowWidth: CGFloat = 3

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
                .stroke(Color.gray, lineWidth: 1.5)

                Path { path in
                    path.move(to: CGPoint(x: tipX, y: tipY))
                    path.addLine(to: CGPoint(x: leftX, y: leftY))
                    path.addLine(to: CGPoint(x: rightX, y: rightY))
                    path.closeSubpath()
                }
                .fill(carColor.swiftUIColor)

                Circle()
                    .fill(carColor.swiftUIColor)
                    .frame(width: 4, height: 4)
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
                group.addTask {
                    await submission?.value
                    await refreshRank(meta, expecting: lapTime)
                }
            }
        }
    }

    /// Reads the player's rank on one board. With `lapTime`, retries a few
    /// times while Game Center has not caught up with that score yet.
    private func refreshRank(_ meta: TrackMetadata, expecting lapTime: TimeInterval? = nil) async {
        let attempts = lapTime == nil ? 1 : 4
        for attempt in 0..<attempts {
            if attempt > 0 { try? await Task.sleep(for: .seconds(2)) }
            // A failed load keeps the cached rank rather than blanking it.
            guard let data = try? await GameCenterManager.shared
                .loadLeaderboard(leaderboardId: meta.leaderboardId, topCount: 1) else { return }
            let rank = data.localPlayer?.rank
            localRanks[meta.id] = rank
            PersistenceManager.setCachedRank(rank, trackId: meta.id)
            guard let lapTime, (data.localPlayer?.lapTime ?? .infinity) > lapTime else { return }
        }
    }

    private func rankColor(for rank: Int) -> Color {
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

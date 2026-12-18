import GameKit
import SwiftUI

struct TrackListView: View {
    private let tracks = TrackRegistry.allTracks
    @State private var localEntries: [String: LeaderboardEntry] = Self.cachedEntries()
    @ObservedObject private var gcManager = GameCenterManager.shared
    @Binding var showingAbout: Bool

    var body: some View {
        List {
            Section {
                ForEach(tracks) { meta in
                    NavigationLink {
                        LeaderboardView(leaderboardId: meta.leaderboardId, trackName: meta.displayName, trackId: meta.id)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                MarqueeText(text: meta.displayName, font: .body, staticAlignment: .leading)
                                Spacer()
                                if meta.isPro {
                                    Image(systemName: "crown.fill")
                                        .font(.caption)
                                        .foregroundStyle(.red)
                                        .accessibilityLabel("Pro circuit")
                                }
                            }
                            HStack {
                                Text("\(meta.flag) \(meta.country)")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                if let entry = localEntries[meta.id] {
                                    Spacer()
                                    if entry.rank != 0 {
                                        Text("P\(entry.rank)")
                                            .font(.system(.caption, design: .monospaced, weight: .bold))
                                            .foregroundStyle(rankColor(for: entry.rank))
                                    }
                                    Group {
                                        if entry.lapTime == .zero {
                                            Text("-:--.---")
                                        } else {
                                            Text(TimeFormatter.format(entry.lapTime))
                                        }
                                    }
                                    .font(.system(.caption, design: .monospaced))
                                    .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
            } header: {
                HStack(spacing: 4) {
                    Image(systemName: "applewatch")
                    Text("Open Crown Prix on your Apple Watch")
                        .bold()
                        .font(.subheadline)
                }
                .foregroundStyle(.red.opacity(0.8))
            }
        }
        .navigationTitle("Crown Prix")
        .refreshable { await loadLocalEntries() }
        .task { await loadLocalEntries() }
        // A lap the watch just sent: show its new rank without a manual refresh.
        .onChange(of: gcManager.lastSubmission) { _, submission in
            guard let submission else { return }
            Task { await refreshEntry(trackId: submission.trackId, expecting: submission.lapTime) }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showingAbout = true } label: {
                    Image(systemName: "info.circle")
                }
            }
        }
    }

    private func loadLocalEntries() async {
        guard GameCenterManager.shared.isAuthenticated else { return }
        // Each track updates as its answer arrives; cached entries stay until then.
        await withTaskGroup(of: Void.self) { group in
            for meta in tracks {
                let trackId = meta.id
                group.addTask { await refreshEntry(trackId: trackId) }
            }
        }
    }

    /// Reads the player's entry on one board. With `lapTime`, retries a few
    /// times while Game Center has not caught up with that score yet.
    private func refreshEntry(trackId: String, expecting lapTime: TimeInterval? = nil) async {
        guard let meta = TrackRegistry.track(byId: trackId) else { return }
        let attempts = lapTime == nil ? 1 : 4
        for attempt in 0..<attempts {
            if attempt > 0 { try? await Task.sleep(for: .seconds(2)) }
            let result = await GameCenterManager.shared.loadLeaderboard(leaderboardId: meta.leaderboardId, topCount: 1)
            // A failed load keeps what is on screen rather than blanking it.
            guard result["error"] as? Bool != true else { return }
            let entry = (result["localPlayer"] as? [String: Any]).flatMap(LeaderboardEntry.from)
            localEntries[trackId] = entry
            Self.saveCachedEntries(localEntries)
            guard let lapTime, (entry?.lapTime ?? .infinity) > lapTime else { return }
        }
    }

    // MARK: - Last known entries

    /// Per Game Center player, so another account never sees these ranks.
    private static var cacheKey: String {
        "localEntry.cache.\(GKLocalPlayer.local.gamePlayerID)"
    }

    private static func cachedEntries() -> [String: LeaderboardEntry] {
        let stored = UserDefaults.standard.dictionary(forKey: cacheKey) as? [String: [String: Any]] ?? [:]
        return stored.compactMapValues(LeaderboardEntry.from)
    }

    private static func saveCachedEntries(_ entries: [String: LeaderboardEntry]) {
        UserDefaults.standard.set(entries.mapValues(\.asDictionary), forKey: cacheKey)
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
    NavigationStack {
        TrackListView(showingAbout: .constant(false))
    }
    .preferredColorScheme(.dark)
    .tint(.red)
}

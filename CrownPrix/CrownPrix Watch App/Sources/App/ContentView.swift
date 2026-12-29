import SwiftUI

enum AppScreen {
    case home
    case trackSelect
    case race(trackId: String)
    case result(data: RaceCompletionData)
    case trackLeaderboard(trackId: String, trackName: String)
}

struct ContentView: View {
    #if SCREENSHOTS
    @State private var screen: AppScreen = ScreenshotMode.initialScreen
    #else
    @State private var screen: AppScreen = .home
    #endif
    @State private var lastResultData: RaceCompletionData?
    @State private var scoreSubmissionTask: Task<Void, Never>?
    /// Set when the track list is opened from a result, so it can wait for
    /// that race's submission before reading the rank.
    @State private var rankRefresh: RaceCompletionData?

    var body: some View {
        switch screen {
        case .home:
            TabView {
                NavigationStack {
                    HomeView(onStart: {
                        rankRefresh = nil
                        screen = .trackSelect
                    })
                }

                NavigationStack {
                    RankingsListView(onStartRace: { trackId in
                        screen = .race(trackId: trackId)
                    })
                }

                NavigationStack {
                    ChampionshipView()
                }
            }
            .tabViewStyle(.page)

        case .trackSelect:
            NavigationStack {
                TrackSelectView(
                    onTrackSelected: { metadata in
                        rankRefresh = nil
                        screen = .race(trackId: metadata.id)
                    },
                    onBack: { screen = .home },
                    pendingSubmission: rankRefresh == nil ? nil : scoreSubmissionTask,
                    submittedTrackId: rankRefresh?.trackId,
                    submittedLapTime: rankRefresh?.lapTime
                )
            }

        case .race(let trackId):
            RaceView(
                trackId: trackId,
                onLapComplete: { data in
                    // Submitted once per lap here: the result screen appears
                    // again when the player comes back from its rankings.
                    lastResultData = data
                    scoreSubmissionTask = Task {
                        try? await GameCenterManager.shared.submitScore(trackId: data.trackId, lapTime: data.lapTime)
                    }
                    screen = .result(data: data)
                },
                onDNF: { screen = .trackSelect }
            )
            .onAppear { PersistenceManager.noteRecentTrack(trackId) }

        case .result(let data):
            ResultView(
                data: data,
                pendingSubmission: scoreSubmissionTask,
                onRetry: { screen = .race(trackId: data.trackId) },
                onBackToTracks: {
                    rankRefresh = data
                    screen = .trackSelect
                },
                onShowLeaderboard: {
                    if let track = TrackRegistry.track(byId: data.trackId) {
                        screen = .trackLeaderboard(trackId: data.trackId, trackName: track.displayName)
                    }
                }
            )

        case .trackLeaderboard(let trackId, let trackName):
            if let track = TrackRegistry.track(byId: trackId) {
                NavigationStack {
                    LeaderboardView(
                        leaderboardId: track.leaderboardId,
                        trackName: trackName,
                        onBack: {
                            if let data = lastResultData {
                                screen = .result(data: data)
                            } else {
                                screen = .home
                            }
                        },
                        trackId: trackId,
                        pendingSubmission: scoreSubmissionTask,
                        submittedLapTime: lastResultData?.lapTime
                    )
                }
            }
        }
    }
}

#Preview {
    ContentView()
}

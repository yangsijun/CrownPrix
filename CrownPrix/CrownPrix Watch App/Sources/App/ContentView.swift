import SwiftUI

enum AppScreen {
    case home
    case trackSelect
    case race(trackId: String)
    case result(data: RaceCompletionData)
    case trackLeaderboard(trackId: String, trackName: String)
}

struct ContentView: View {
    @State private var screen: AppScreen = .home
    @State private var lastTrackId: String?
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
                        lastTrackId = trackId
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
                        lastTrackId = metadata.id
                        screen = .race(trackId: metadata.id)
                    },
                    onBack: { screen = .home },
                    initialTrackId: lastTrackId,
                    pendingSubmission: rankRefresh == nil ? nil : scoreSubmissionTask,
                    submittedTrackId: rankRefresh?.trackId,
                    submittedLapTime: rankRefresh?.lapTime
                )
            }

        case .race(let trackId):
            RaceView(
                trackId: trackId,
                onLapComplete: { data in screen = .result(data: data) },
                onDNF: { screen = .trackSelect }
            )

        case .result(let data):
            ResultView(
                data: data,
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
            .onAppear {
                lastResultData = data
                scoreSubmissionTask = Task {
                    try? await GameCenterManager.shared.submitScore(trackId: data.trackId, lapTime: data.lapTime)
                }
            }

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

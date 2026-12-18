import Foundation

struct TrackMetadata: Identifiable, Hashable {
    let id: String
    let displayName: String
    let country: String
    let flag: String
    let svgFilename: String
    let racingDirectionReversed: Bool
    /// Pro tracks are off the season calendar. Anyone can see their boards;
    /// only Pro players can race them, and they do not score championship points.
    var isPro: Bool = false

    var leaderboardId: String { LeaderboardIDs.lapTime(id) }
}

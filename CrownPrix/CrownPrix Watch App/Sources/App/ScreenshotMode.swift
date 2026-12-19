#if SCREENSHOTS
import Foundation

/// App Store capture build only (see docs/screenshots.md): fills the watch app
/// from the dataset file and opens it on the screen named by `CP_SCREEN`.
/// The SCREENSHOTS flag is never set by a scheme, so no shipped build has this.
enum ScreenshotMode {
    struct Data: Decodable {
        let watch: Watch
    }

    struct Watch: Decodable {
        let recent: [String]
        let bestTimes: [String: Double]
        let ranks: [String: Int]
        let car: Car
        let result: Result
        let races: [String: Pose]
    }

    struct Car: Decodable {
        let body, helmet, livery, accent: String
        let number: Int
    }

    struct Result: Decodable {
        let trackId: String
        let lapTime: Double
        let sectorTimes: [Double]
        let sectorColors: [String]
        let previousBest: Double
        let recordHolder: String
        let record: Double
    }

    /// A frozen moment of a race.
    struct Pose: Decodable {
        let trackId: String
        /// Start lights on, for the grid. nil: the race is running.
        let lights: Int?
        /// Position along the lap, 0..<1.
        let progress: Double
        /// Units left (+) or right (-) of the centre line.
        let offset: Double
        /// Degrees the car points left (+) of the track direction.
        let yaw: Double
        let time: Double
        let kmh: Double
        let sectors: [Sector]
    }

    struct Sector: Decodable {
        let time: Double
        let color: String
    }

    static let screenName = ProcessInfo.processInfo.environment["CP_SCREEN"] ?? "tracks"

    static let data: Watch = {
        let path = ProcessInfo.processInfo.environment["CP_DATASET"]!
        return try! JSONDecoder().decode(Data.self, from: Foundation.Data(contentsOf: URL(fileURLWithPath: path))).watch
    }()

    static var pose: Pose? { data.races[screenName] }

    /// "drive:<track>" drives the track by itself, for the Pro tab's clips.
    static var driveTrackId: String? {
        screenName.hasPrefix("drive:") ? String(screenName.dropFirst("drive:".count)) : nil
    }

    static var initialScreen: AppScreen {
        if let driveTrackId { return .race(trackId: driveTrackId) }
        if let pose { return .race(trackId: pose.trackId) }
        switch screenName {
        case "result":
            let r = data.result
            return .result(data: RaceCompletionData(
                trackId: r.trackId,
                lapTime: r.lapTime,
                sectorTimes: r.sectorTimes,
                sectorColors: r.sectorColors.map(color),
                previousBestLapTime: r.previousBest
            ))
        case "home":
            return .home
        default:
            return .trackSelect
        }
    }

    static func color(_ name: String) -> SectorColor {
        switch name {
        case "purple": return .purple
        case "green": return .green
        case "yellow": return .yellow
        default: return .white
        }
    }

    /// Writes the dataset where the app normally keeps its records. Runs before
    /// any view or ProStore reads them.
    static func seed() {
        let defaults = UserDefaults.standard
        defaults.set(LeaderboardIDs.generation, forKey: "leaderboardGeneration")
        defaults.set(PersistenceManager.trackGeometryVersion, forKey: "trackGeometryVersion")
        defaults.set(!["garage-free", "garage-pro"].contains(screenName), forKey: "pro.unlockedOnPhone")
        for (id, time) in data.bestTimes { PersistenceManager.forceSetBestTime(trackId: id, time: time) }
        for (id, rank) in data.ranks { PersistenceManager.setCachedRank(rank, trackId: id) }
        data.recent.reversed().forEach(PersistenceManager.noteRecentTrack)
        CarStyle.saved = CarStyle(
            body: CarColor(rawValue: data.car.body)!,
            helmet: HelmetColor(rawValue: data.car.helmet)!,
            livery: Livery(rawValue: data.car.livery)!,
            accent: CarColor(rawValue: data.car.accent)!,
            number: data.car.number
        )
    }

    static var resultBoard: LeaderboardData {
        let top = LeaderboardEntry(rank: 1, playerName: data.result.recordHolder, lapTime: data.result.record, isLocalPlayer: false)
        return LeaderboardData(topEntries: [top], localPlayer: nil, totalPlayerCount: 1)
    }
}
#endif

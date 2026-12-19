#if SCREENSHOTS
import SwiftUI

/// App Store capture build only (see docs/screenshots.md): answers Game Center
/// reads from the dataset file and opens the app on the screen named by
/// `CP_SCREEN`. The SCREENSHOTS flag is never set by a scheme, so no shipped
/// build has this.
enum ScreenshotMode {
    struct Data: Decodable {
        let localPlayer: String
        let boards: [String: Board]
        let laps: [LapTrace]
    }

    struct Board: Decodable {
        let totalCount: Int
        let entries: [Entry]
        let sectors: [Entry]
    }

    struct Entry: Decodable {
        let name: String
        let time: Double
    }

    static let data: Data = {
        let path = ProcessInfo.processInfo.environment["CP_DATASET"]!
        return try! JSONDecoder().decode(Data.self, from: Foundation.Data(contentsOf: URL(fileURLWithPath: path)))
    }()

    static func entries(trackId: String) -> [LeaderboardEntry] {
        (data.boards[trackId]?.entries ?? []).enumerated().map { i, entry in
            LeaderboardEntry(rank: i + 1, playerName: entry.name, lapTime: entry.time,
                             isLocalPlayer: entry.name == data.localPlayer)
        }
    }

    static func leaderboard(id: String, topCount: Int) -> [String: Any] {
        guard let meta = TrackRegistry.allTracks.first(where: { $0.leaderboardId == id }) else {
            return ["entries": [], "localPlayer": NSNull(), "error": true]
        }
        let all = entries(trackId: meta.id)
        return [
            "entries": all.prefix(topCount).map(\.asDictionary),
            "localPlayer": all.first(where: \.isLocalPlayer)?.asDictionary as Any,
            "totalCount": data.boards[meta.id]?.totalCount ?? all.count,
        ]
    }

    static func sectorRecords(trackId: String) -> [GameCenterManager.SectorRecord?] {
        (data.boards[trackId]?.sectors ?? []).enumerated().map { i, entry in
            GameCenterManager.SectorRecord(sector: i, playerName: entry.name, time: entry.time)
        }
    }
}

/// ContentView's tabs, opened on the requested screen.
struct ScreenshotRoot: View {
    private enum Route: Hashable { case board(String), analysis(String), laps(String) }

    @State private var tab: String
    @State private var path: [Route]

    init() {
        // "championship", "garage", "pro", "rankings", "board:<track>", "laps:<track>" or "analysis:<track>"
        let parts = (ProcessInfo.processInfo.environment["CP_SCREEN"] ?? "rankings").split(separator: ":").map(String.init)
        switch parts[0] {
        case "board": _tab = State(initialValue: "rankings"); _path = State(initialValue: [.board(parts[1])])
        case "laps": _tab = State(initialValue: "rankings"); _path = State(initialValue: [.laps(parts[1])])
        case "analysis", "analysis-clip": _tab = State(initialValue: "rankings"); _path = State(initialValue: [.analysis(parts[1])])
        case "garage-free", "garage-number": _tab = State(initialValue: "garage"); _path = State(initialValue: [])
        case "pro-locked": _tab = State(initialValue: "pro"); _path = State(initialValue: [])
        default: _tab = State(initialValue: parts[0]); _path = State(initialValue: [])
        }
    }

    var body: some View {
        TabView(selection: $tab) {
            NavigationStack(path: $path) {
                TrackListView(showingAbout: .constant(false))
                    .navigationDestination(for: Route.self) { destination($0) }
            }
            .tabItem { Label("Rankings", systemImage: "list.number") }
            .tag("rankings")

            NavigationStack { ChampionshipView() }
                .tabItem { Label("Championship", systemImage: "trophy.fill") }
                .tag("championship")

            NavigationStack { GarageView() }
                .tabItem { Label("Garage", systemImage: "paintpalette.fill") }
                .tag("garage")

            NavigationStack { ProView() }
                .tabItem { Label("Pro", systemImage: "crown.fill") }
                .tag("pro")
        }
    }

    @ViewBuilder
    private func destination(_ route: Route) -> some View {
        switch route {
        case .board(let id):
            if let meta = TrackRegistry.track(byId: id) {
                LeaderboardView(leaderboardId: meta.leaderboardId, trackName: meta.displayName, trackId: id)
            }
        case .laps(let id):
            LapHistoryView(trackId: id, trackName: TrackRegistry.track(byId: id)?.displayName ?? id)
        case .analysis(let id):
            if let meta = TrackRegistry.track(byId: id), let lap = LapStore.shared.fastestLap(for: id) {
                LapAnalysisView(lap: lap, trackName: meta.displayName)
                    .toolbar(ProcessInfo.processInfo.environment["CP_SCREEN"]?.hasPrefix("analysis-clip") == true ? .hidden : .automatic, for: .tabBar)
            }
        }
    }
}
#endif

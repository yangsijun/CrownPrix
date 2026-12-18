import Foundation

enum TrackRegistry {
    static let allTracks: [TrackMetadata] = {
        var tracks: [TrackMetadata] = [
            // 2027 season calendar order; Pro circuits (not on it) follow.
            TrackMetadata(id: "bahrain", displayName: "Sakhir", country: "Bahrain", flag: "🇧🇭"),
            TrackMetadata(id: "jeddah", displayName: "Jeddah", country: "Saudi Arabia", flag: "🇸🇦"),
            TrackMetadata(id: "albertpark", displayName: "Melbourne", country: "Australia", flag: "🇦🇺"),
            TrackMetadata(id: "suzuka", displayName: "Mie", country: "Japan", flag: "🇯🇵"),
            TrackMetadata(id: "shanghai", displayName: "Shanghai", country: "China", flag: "🇨🇳"),
            TrackMetadata(id: "miami", displayName: "Miami", country: "USA", flag: "🇺🇸"),
            TrackMetadata(id: "gillesvilleneuve", displayName: "Montréal", country: "Canada", flag: "🇨🇦"),
            TrackMetadata(id: "monaco", displayName: "Monte Carlo", country: "Monaco", flag: "🇲🇨"),
            TrackMetadata(id: "portimao", displayName: "Portimão", country: "Portugal", flag: "🇵🇹"),
            TrackMetadata(id: "silverstone", displayName: "Northampton", country: "UK", flag: "🇬🇧"),
            TrackMetadata(id: "redbull", displayName: "Spielberg", country: "Austria", flag: "🇦🇹"),
            TrackMetadata(id: "spa", displayName: "Ardennes", country: "Belgium", flag: "🇧🇪"),
            TrackMetadata(id: "hungaroring", displayName: "Budapest", country: "Hungary", flag: "🇭🇺"),
            TrackMetadata(id: "monza", displayName: "Brianza", country: "Italy", flag: "🇮🇹"),
            TrackMetadata(id: "madring", displayName: "Madrid", country: "Spain", flag: "🇪🇸"),
            TrackMetadata(id: "baku", displayName: "Baku", country: "Azerbaijan", flag: "🇦🇿"),
            TrackMetadata(id: "istanbul", displayName: "Istanbul", country: "Türkiye", flag: "🇹🇷"),
            TrackMetadata(id: "marinabay", displayName: "Singapore (Marina Bay)", country: "Singapore", flag: "🇸🇬"),
            TrackMetadata(id: "americas", displayName: "Austin", country: "USA", flag: "🇺🇸"),
            TrackMetadata(id: "hermanosrodriguez", displayName: "Mexico City", country: "Mexico", flag: "🇲🇽"),
            TrackMetadata(id: "interlagos", displayName: "São Paulo (Interlagos)", country: "Brazil", flag: "🇧🇷"),
            TrackMetadata(id: "lasvegas", displayName: "Las Vegas", country: "USA", flag: "🇺🇸"),
            TrackMetadata(id: "losail", displayName: "Lusail", country: "Qatar", flag: "🇶🇦"),
            TrackMetadata(id: "abudhabi", displayName: "Abu Dhabi", country: "UAE", flag: "🇦🇪"),
            TrackMetadata(id: "catalunya", displayName: "Barcelona (Catalunya)", country: "Spain", flag: "🇪🇸", isPro: true),
            TrackMetadata(id: "zandvoort", displayName: "North Holland", country: "Netherlands", flag: "🇳🇱", isPro: true),
            TrackMetadata(id: "sepang", displayName: "Kuala Lumpur (Sepang)", country: "Malaysia", flag: "🇲🇾", isPro: true),
            TrackMetadata(id: "imola", displayName: "Bologna", country: "Italy", flag: "🇮🇹", isPro: true),
        ]
        #if DEBUG
        tracks.insert(TrackMetadata(id: "dev", displayName: "Dev Circuit", country: "Debug", flag: "🏴"), at: 0)
        #endif
        return tracks
    }()

    // Keep these IDs isolated even when a Release phone receives a Debug watch message.
    private static let developmentTrackIDs: Set<String> = ["dev"]

    static func isDevelopmentTrack(_ id: String) -> Bool {
        developmentTrackIDs.contains(id)
    }

    static func isDevelopmentLeaderboard(_ leaderboardId: String) -> Bool {
        developmentTrackIDs.contains { id in
            leaderboardId == LeaderboardIDs.lapTime(id)
                || (0..<3).contains { leaderboardId == LeaderboardIDs.sector(id, $0) }
        }
    }

    static var competitiveTracks: [TrackMetadata] {
        allTracks.filter { !isDevelopmentTrack($0.id) }
    }

    /// The season calendar: competitive tracks that are not Pro.
    static var championshipTracks: [TrackMetadata] {
        competitiveTracks.filter { !$0.isPro }
    }

    static func countsForChampionship(_ id: String) -> Bool {
        championshipTracks.contains { $0.id == id }
    }

    static func track(byId id: String) -> TrackMetadata? {
        allTracks.first { $0.id == id }
    }

    static var sortedByName: [TrackMetadata] {
        allTracks.sorted { $0.displayName < $1.displayName }
    }
}

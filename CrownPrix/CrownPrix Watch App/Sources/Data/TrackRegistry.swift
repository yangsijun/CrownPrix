import Foundation

enum TrackRegistry {
    static let allTracks: [TrackMetadata] = {
        var tracks: [TrackMetadata] = [
            // 2027 season calendar order; Pro circuits (not on it) follow.
            TrackMetadata(id: "bahrain", displayName: "Sakhir", country: "Bahrain", flag: "🇧🇭",
                          svgFilename: "RaceCircuitBahrain", racingDirectionReversed: false),
            TrackMetadata(id: "jeddah", displayName: "Jeddah", country: "Saudi Arabia", flag: "🇸🇦",
                          svgFilename: "RaceCircuitJeddah", racingDirectionReversed: false),
            TrackMetadata(id: "albertpark", displayName: "Melbourne", country: "Australia", flag: "🇦🇺",
                          svgFilename: "RaceCircuitAlbertPark", racingDirectionReversed: false),
            TrackMetadata(id: "suzuka", displayName: "Mie", country: "Japan", flag: "🇯🇵",
                          svgFilename: "RaceCircuitSuzuka", racingDirectionReversed: false),
            TrackMetadata(id: "shanghai", displayName: "Shanghai", country: "China", flag: "🇨🇳",
                          svgFilename: "RaceCircuitShanghai", racingDirectionReversed: false),
            TrackMetadata(id: "miami", displayName: "Miami", country: "USA", flag: "🇺🇸",
                          svgFilename: "RaceCircuitMiami", racingDirectionReversed: false),
            TrackMetadata(id: "gillesvilleneuve", displayName: "Montréal", country: "Canada", flag: "🇨🇦",
                          svgFilename: "RaceCircuitGillesVilleneuve", racingDirectionReversed: false),
            TrackMetadata(id: "monaco", displayName: "Monte Carlo", country: "Monaco", flag: "🇲🇨",
                          svgFilename: "RaceCircuitMonaco", racingDirectionReversed: false),
            TrackMetadata(id: "portimao", displayName: "Portimão", country: "Portugal", flag: "🇵🇹",
                          svgFilename: "RaceCircuitPortimao", racingDirectionReversed: false),
            TrackMetadata(id: "silverstone", displayName: "Northampton", country: "UK", flag: "🇬🇧",
                          svgFilename: "RaceCircuitSilverstone", racingDirectionReversed: false),
            TrackMetadata(id: "redbull", displayName: "Spielberg", country: "Austria", flag: "🇦🇹",
                          svgFilename: "RaceCircuitRedBull", racingDirectionReversed: false),
            TrackMetadata(id: "spa", displayName: "Ardennes", country: "Belgium", flag: "🇧🇪",
                          svgFilename: "RaceCircuitSpa", racingDirectionReversed: false),
            TrackMetadata(id: "hungaroring", displayName: "Budapest", country: "Hungary", flag: "🇭🇺",
                          svgFilename: "RaceCircuitHungaroring", racingDirectionReversed: false),
            TrackMetadata(id: "monza", displayName: "Brianza", country: "Italy", flag: "🇮🇹",
                          svgFilename: "RaceCircuitMonza", racingDirectionReversed: false),
            TrackMetadata(id: "madring", displayName: "Madrid", country: "Spain", flag: "🇪🇸",
                          svgFilename: "RaceCircuitMadring", racingDirectionReversed: false),
            TrackMetadata(id: "baku", displayName: "Baku", country: "Azerbaijan", flag: "🇦🇿",
                          svgFilename: "RaceCircuitBaku", racingDirectionReversed: false),
            TrackMetadata(id: "istanbul", displayName: "Istanbul", country: "Türkiye", flag: "🇹🇷",
                          svgFilename: "RaceCircuitIstanbul", racingDirectionReversed: false),
            TrackMetadata(id: "marinabay", displayName: "Singapore (Marina Bay)", country: "Singapore", flag: "🇸🇬",
                          svgFilename: "RaceCircuitMarinaBay", racingDirectionReversed: false),
            TrackMetadata(id: "americas", displayName: "Austin", country: "USA", flag: "🇺🇸",
                          svgFilename: "RaceCircuitAmericas", racingDirectionReversed: false),
            TrackMetadata(id: "hermanosrodriguez", displayName: "Mexico City", country: "Mexico", flag: "🇲🇽",
                          svgFilename: "RaceCircuitHermanosRodriguez", racingDirectionReversed: false),
            TrackMetadata(id: "interlagos", displayName: "São Paulo (Interlagos)", country: "Brazil", flag: "🇧🇷",
                          svgFilename: "RaceCircuitInterlagos", racingDirectionReversed: false),
            TrackMetadata(id: "lasvegas", displayName: "Las Vegas", country: "USA", flag: "🇺🇸",
                          svgFilename: "RaceCircuitLasVegas", racingDirectionReversed: false),
            TrackMetadata(id: "losail", displayName: "Lusail", country: "Qatar", flag: "🇶🇦",
                          svgFilename: "RaceCircuitLosail", racingDirectionReversed: false),
            TrackMetadata(id: "abudhabi", displayName: "Abu Dhabi", country: "UAE", flag: "🇦🇪",
                          svgFilename: "RaceCircuitAbuDhabi", racingDirectionReversed: false),
            TrackMetadata(id: "catalunya", displayName: "Barcelona (Catalunya)", country: "Spain", flag: "🇪🇸",
                          svgFilename: "RaceCircuitCatalunya", racingDirectionReversed: false, isPro: true),
            TrackMetadata(id: "zandvoort", displayName: "North Holland", country: "Netherlands", flag: "🇳🇱",
                          svgFilename: "RaceCircuitZandvoort", racingDirectionReversed: false, isPro: true),
            TrackMetadata(id: "sepang", displayName: "Kuala Lumpur (Sepang)", country: "Malaysia", flag: "🇲🇾",
                          svgFilename: "RaceCircuitSepang", racingDirectionReversed: false, isPro: true),
            TrackMetadata(id: "imola", displayName: "Bologna", country: "Italy", flag: "🇮🇹",
                          svgFilename: "RaceCircuitImola", racingDirectionReversed: false, isPro: true),
        ]
        #if DEBUG
        tracks.insert(TrackMetadata(
            id: "dev",
            displayName: "Dev Circuit",
            country: "Debug",
            flag: "🏴",
            svgFilename: "RaceCircuitBahrain",
            racingDirectionReversed: false
        ), at: 0)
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

import Foundation

struct RaceCompletionData {
    let trackId: String
    let lapTime: TimeInterval
    let sectorTimes: [TimeInterval?]
    let sectorColors: [SectorColor]
    let previousBestLapTime: TimeInterval?

    /// Whether this lap is the fastest on the board. `p1` is the board's first
    /// entry, nil when the board is empty.
    func isFastestLap(p1: LeaderboardEntry?) -> Bool {
        // Game Center stores whole milliseconds, so compare at that precision.
        let lapMs = Int(lapTime * 1000)
        func isSlower(than time: TimeInterval) -> Bool { lapMs > Int((time * 1000).rounded()) }
        // The board can lag behind our own laps, so check our best as well.
        if let previousBestLapTime, isSlower(than: previousBestLapTime) { return false }
        guard let p1 else { return true }
        return !isSlower(than: p1.lapTime)
    }
}

struct RaceResult {
    let trackId: String
    let lapTime: TimeInterval
    let date: Date
}

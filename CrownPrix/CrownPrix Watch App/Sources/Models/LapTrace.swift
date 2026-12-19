import Foundation

/// One completed lap and where the car was along the track. Every lap is
/// recorded, Pro or not, so analysis (and later the ghost car) works right
/// after a purchase, including for laps driven before it.
/// The iPhone app has an identical copy of this type: keep them in step.
// Plain data: encoded and decoded off the main actor.
nonisolated struct LapTrace: Codable, Identifiable, Equatable {
    static let formatVersion = 1

    var version = LapTrace.formatVersion
    let id: UUID
    let trackId: String
    let date: Date
    let lapTime: Double
    let sectorTimes: [Double?]
    /// Element i: race time when the car's net forward distance first reached
    /// i + 1 track points, and where the car was at that moment.
    let times: [Float]
    let xs: [Float]
    let ys: [Float]
    /// The car as it looked on this lap; nil for laps from before it was kept.
    var car: CarStyle?

    static let keptFastest = 10
    static let keptLatest = 50

    /// The laps of one circuit worth keeping, newest first: the fastest ones
    /// and the latest ones.
    static func kept(from laps: [LapTrace]) -> [LapTrace] {
        let newest = laps.sorted { $0.date > $1.date }
        let fastest = Set(laps.sorted { $0.lapTime < $1.lapTime }.prefix(keptFastest).map(\.id))
        return newest.enumerated().filter { $0.offset < keptLatest || fastest.contains($0.element.id) }.map(\.element)
    }
}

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
}

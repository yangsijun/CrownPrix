import Foundation

final class LapDetector {
    enum State {
        case preStart
        case racing
        case passedSector1
        case passedSector2
        case lapComplete
    }

    private(set) var state: State = .preStart
    private let totalSegments: Int
    private let sectorBoundaries: [Int]
    private let progress: TrackProgress
    var onLapComplete: (() -> Void)?

    init(trackId: String, trackData: TrackData) {
        self.totalSegments = trackData.points.count
        self.sectorBoundaries = SectorConfig.boundaries(for: trackId, segmentCount: trackData.points.count)
        self.progress = TrackProgress(totalSegments: trackData.points.count)
    }

    func startRace() {
        progress.reset()
        state = .racing
    }

    /// A lap needs a full forward distance; merely visiting each sector's
    /// segments was satisfiable by reversing across the start line.
    func update(currentSegmentIndex: Int) {
        guard state != .preStart, state != .lapComplete else { return }
        progress.update(currentSegmentIndex: currentSegmentIndex)
        let distance = progress.distance

        if distance >= totalSegments {
            state = .lapComplete
            onLapComplete?()
        } else if distance >= sectorBoundaries[1] {
            state = .passedSector2
        } else if distance >= sectorBoundaries[0] {
            state = .passedSector1
        } else {
            state = .racing
        }
    }

    func reset() {
        state = .preStart
    }
}

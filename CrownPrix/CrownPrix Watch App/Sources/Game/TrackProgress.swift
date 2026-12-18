import Foundation

/// Net forward distance (in segments) driven since the start line.
///
/// Laps and sectors are judged on this instead of on which segment the car is
/// in: driving backwards subtracts distance, so turning round at the start and
/// reversing into the last sector can no longer complete a short "lap".
final class TrackProgress {
    private let totalSegments: Int
    private var previousIndex: Int = 0
    private(set) var distance: Int = 0

    init(totalSegments: Int) {
        self.totalSegments = totalSegments
    }

    func reset() {
        previousIndex = 0
        distance = 0
    }

    func update(currentSegmentIndex: Int) {
        // The segment search moves at most segmentSearchWindow per frame, so
        // any step longer than half the track is the start/finish wrap.
        var delta = currentSegmentIndex - previousIndex
        if delta > totalSegments / 2 {
            delta -= totalSegments
        } else if delta < -totalSegments / 2 {
            delta += totalSegments
        }
        distance += delta
        previousIndex = currentSegmentIndex
    }
}

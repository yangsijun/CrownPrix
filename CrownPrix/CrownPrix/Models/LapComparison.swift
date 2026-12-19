import Foundation

/// How one lap compares with another, point by point along the track.
struct LapComparison {
    let lap: LapTrace
    let reference: LapTrace

    /// Seconds the lap is behind the reference at each track point
    /// (negative: ahead).
    let gaps: [Double]

    /// GapMapView draws 100 stretches; each needs at least one point.
    static let minimumPoints = 100

    init?(lap: LapTrace, reference: LapTrace) {
        guard lap.times.count == reference.times.count, lap.times.count >= Self.minimumPoints else { return nil }
        self.lap = lap
        self.reference = reference
        gaps = zip(lap.times, reference.times).map { Double($0) - Double($1) }
    }

    var totalGap: Double { lap.lapTime - reference.lapTime }

    /// Time gained (negative) or lost (positive) over each of `count` equal
    /// stretches of track.
    func stretchChanges(count: Int) -> [Double] {
        let n = gaps.count
        return (0..<count).map { i in
            let start = i * n / count
            let end = (i + 1) * n / count - 1
            let before = start == 0 ? 0 : gaps[start - 1]
            return gaps[end] - before
        }
    }

    /// Track points where sectors 2 and 3 begin, found from the lap's own sector
    /// times. Empty when a sector time is missing.
    var sectorStarts: [Int] {
        guard lap.sectorTimes.count == 3, let s1 = lap.sectorTimes[0], let s2 = lap.sectorTimes[1] else { return [] }
        // `times` is Float, so compare at Float precision.
        return [s1, s1 + s2].compactMap { end in lap.times.firstIndex { $0 >= Float(end) - 0.0005 } }
    }

    /// Per sector: lap minus reference, nil when either sector is missing.
    var sectorGaps: [Double?] {
        (0..<3).map { i in
            guard i < lap.sectorTimes.count, i < reference.sectorTimes.count,
                  let a = lap.sectorTimes[i], let b = reference.sectorTimes[i] else { return nil }
            return a - b
        }
    }
}

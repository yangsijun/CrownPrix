import CoreGraphics
import Foundation

/// Records when and where the car first reaches each track point.
/// Uses net forward distance, like LapDetector, so reversing adds nothing.
final class LapRecorder {
    private let pointCount: Int
    private let progress: TrackProgress
    private var times: [Float] = []
    private var xs: [Float] = []
    private var ys: [Float] = []
    private var isRecording = false

    init(pointCount: Int) {
        self.pointCount = pointCount
        self.progress = TrackProgress(totalSegments: pointCount)
    }

    func start() {
        progress.reset()
        times.removeAll(keepingCapacity: true)
        xs.removeAll(keepingCapacity: true)
        ys.removeAll(keepingCapacity: true)
        times.reserveCapacity(pointCount)
        xs.reserveCapacity(pointCount)
        ys.reserveCapacity(pointCount)
        isRecording = true
    }

    /// Call every frame before LapDetector.update, so the frame that ends the
    /// lap is recorded too.
    func update(segmentIndex: Int, time: TimeInterval, position: CGPoint) {
        guard isRecording else { return }
        progress.update(currentSegmentIndex: segmentIndex)
        let reached = min(progress.distance, pointCount)
        while times.count < reached {
            times.append(Float(time))
            xs.append(Float(position.x))
            ys.append(Float(position.y))
        }
    }

    func finish(trackId: String, lapTime: TimeInterval, sectorTimes: [TimeInterval?], car: CarStyle? = nil, date: Date = Date()) -> LapTrace? {
        guard isRecording, !times.isEmpty else { return nil }
        isRecording = false
        // The lap ends on the frame that reaches the last point; pad in case
        // the final step skipped points.
        while times.count < pointCount {
            times.append(Float(lapTime))
            xs.append(xs[xs.count - 1])
            ys.append(ys[ys.count - 1])
        }
        return LapTrace(
            id: UUID(),
            trackId: trackId,
            date: date,
            lapTime: lapTime,
            sectorTimes: sectorTimes,
            times: times,
            xs: xs,
            ys: ys,
            car: car
        )
    }
}

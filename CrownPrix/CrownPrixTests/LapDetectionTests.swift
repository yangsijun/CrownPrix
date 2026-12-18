import XCTest
@testable import CrownPrix_Watch_App

/// Laps and sectors must only count forward driving. Both exploit paths below
/// were accepted by 2.0.x and produced ~66%-distance laps plus 0.2s / 1-2s
/// sector records on the boards.
@MainActor
final class LapDetectionTests: XCTestCase {
    private let trackId = "suzuka"
    private var n = 0
    private var b: [Int] = []
    private var lap: LapDetector!
    private var sectors: SectorDetector!
    private var lapDone = false
    private var t: TimeInterval = 0

    override func setUp() async throws {
        let data = try TrackLoader.loadTrackData(trackId: trackId)
        n = data.points.count
        b = SectorConfig.boundaries(for: trackId, segmentCount: n)
        lap = LapDetector(trackId: trackId, trackData: data)
        sectors = SectorDetector(trackId: trackId, segmentCount: n)
        lapDone = false
        t = 0
        lap.onLapComplete = { [unowned self] in lapDone = true }
        lap.startRace()
        sectors.startRace()
    }

    /// Feeds segments in the same order as GameScene: lap first, then sectors.
    private func drive(_ path: [Int]) {
        for i in path {
            t += 0.05
            lap.update(currentSegmentIndex: i)
            sectors.update(currentSegmentIndex: i, elapsedTime: t)
            if lapDone { return }
        }
    }

    private func forward(_ from: Int, _ to: Int) -> [Int] { (from...to).map { $0 % n } }
    private func backward(_ from: Int, _ to: Int) -> [Int] { stride(from: from, through: to, by: -1).map { ($0 + n) % n } }

    func testFullForwardLapCompletesWithAllSectors() {
        drive(forward(1, n + 1))
        XCTAssertTrue(lapDone)
        XCTAssertEqual(lap.state, .lapComplete)
        let s = sectors.sectorTimes
        XCTAssertEqual(s[0]!, Double(b[0]) * 0.05, accuracy: 0.001)
        XCTAssertEqual(s[1]!, Double(b[1] - b[0]) * 0.05, accuracy: 0.001)
    }

    /// Turn round at the start, reverse through sector 3, U-turn on the
    /// sector 2/3 boundary, drive back over the line.
    func testReverseIntoLastSectorDoesNotCompleteLap() {
        drive(backward(n - 1, b[1] - 2) + forward(b[1] - 1, n + 1))
        XCTAssertFalse(lapDone)
        XCTAssertEqual(sectors.currentSector, 0)
        XCTAssertNil(sectors.sectorTimes[1])
    }

    /// Drive into sector 2, reverse back over the start line, U-turn and
    /// cross it again.
    func testReversingOverStartLineDoesNotCompleteLap() {
        drive(forward(1, b[0] + 2) + backward(b[0] + 1, -5) + forward(-4, 2))
        XCTAssertFalse(lapDone)
        XCTAssertEqual(sectors.currentSector, 1)
        XCTAssertNil(sectors.sectorTimes[1])
    }

    /// Going backwards costs distance that has to be driven again.
    func testReversingMidLapStillNeedsFullDistance() {
        drive(forward(1, b[0] + 50) + backward(b[0] + 49, b[0] - 50) + forward(b[0] - 49, n - 1))
        XCTAssertFalse(lapDone)
        drive(forward(n, n + 1))
        XCTAssertTrue(lapDone)
    }
}

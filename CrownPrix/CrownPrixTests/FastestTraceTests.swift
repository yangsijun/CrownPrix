import XCTest
@testable import CrownPrix_Watch_App

/// The stored fastest trace must go when the record it belongs to goes.
@MainActor
final class FastestTraceTests: XCTestCase {
    override func setUp() async throws { PersistenceManager.clearAllRecords() }
    override func tearDown() async throws { PersistenceManager.clearAllRecords() }

    private func drive(_ trackId: String, _ lapTime: Double) {
        LapTraceStore.saveIfFastest(LapTrace(
            id: UUID(), trackId: trackId, date: Date(), lapTime: lapTime,
            sectorTimes: [nil, nil, nil], times: [1], xs: [0], ys: [0]
        ))
        PersistenceManager.saveBestTime(trackId: trackId, time: lapTime)
    }

    private func ghost(_ trackId: String) -> Double? { LapTraceStore.fastestTrace(trackId: trackId)?.lapTime }

    func testKeepsTheFastestLap() {
        drive("spa", 80); drive("spa", 79); drive("spa", 81)
        XCTAssertEqual(ghost("spa"), 79)
    }

    /// Account change and track geometry change both clear all records. The
    /// next owner's synced best may be faster than the old trace.
    func testClearingAllRecordsRemovesTraces() {
        drive("spa", 80)
        PersistenceManager.clearAllRecords()
        PersistenceManager.forceSetBestTime(trackId: "spa", time: 75)
        XCTAssertNil(ghost("spa"))
    }

    func testClearingOneRecordRemovesOnlyItsTrace() {
        drive("spa", 80); drive("monza", 70)
        PersistenceManager.clearBestTime(trackId: "spa")
        PersistenceManager.forceSetBestTime(trackId: "spa", time: 75)
        XCTAssertNil(ghost("spa"))
        XCTAssertEqual(ghost("monza"), 70)
    }

    /// The server deleted our 78 and reports 80: the 78 must not come back as
    /// a ghost, nor block the next lap from being stored.
    func testTraceFasterThanTheRecordIsIgnoredAndReplaced() {
        drive("spa", 78)
        PersistenceManager.forceSetBestTime(trackId: "spa", time: 80)
        XCTAssertNil(ghost("spa"))
        drive("spa", 79)
        XCTAssertEqual(ghost("spa"), 79)
    }

    /// Game Center's copy of the same lap has whole milliseconds only.
    func testMillisecondRoundingKeepsTheTrace() {
        drive("spa", 78.1239)
        PersistenceManager.forceSetBestTime(trackId: "spa", time: 78.123)
        XCTAssertEqual(ghost("spa"), 78.1239)
    }
}

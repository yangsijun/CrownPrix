import XCTest
@testable import CrownPrix_Watch_App

@MainActor
final class FastestLapTests: XCTestCase {
    private func isFastest(_ lap: TimeInterval, p1: TimeInterval?, own: Bool = false, previousBest: TimeInterval? = nil) -> Bool {
        RaceCompletionData(
            trackId: "spa", lapTime: lap, sectorTimes: [nil, nil, nil],
            sectorColors: [.white, .white, .white], previousBestLapTime: previousBest
        ).isFastestLap(p1: p1.map { LeaderboardEntry(rank: 1, playerName: "P1", lapTime: $0, isLocalPlayer: own) })
    }

    func testSlowerThanOwnP1IsNotFastest() {
        XCTAssertFalse(isFastest(80, p1: 78.123, own: true, previousBest: 78.1234))
    }

    /// Right after two laps the board may still miss the first, faster one.
    func testSlowerThanOwnBestIsNotFastestOnALaggingBoard() {
        XCTAssertFalse(isFastest(79, p1: 80, previousBest: 78))
        XCTAssertFalse(isFastest(79, p1: nil, previousBest: 78))
    }

    func testSlowerThanAnotherPlayerIsNotFastest() {
        XCTAssertFalse(isFastest(80, p1: 78))
    }

    func testFasterThanP1IsFastest() {
        XCTAssertTrue(isFastest(77, p1: 78, previousBest: 79))
        XCTAssertTrue(isFastest(77, p1: 78, own: true, previousBest: 78))
    }

    /// Game Center keeps whole milliseconds, so this lap reads back shorter.
    func testThisLapAlreadyOnTheBoardIsFastest() {
        XCTAssertTrue(isFastest(78.1239, p1: 78.123, own: true, previousBest: 79))
    }

    func testFirstLapOnAnEmptyBoardIsFastest() {
        XCTAssertTrue(isFastest(80, p1: nil))
    }
}

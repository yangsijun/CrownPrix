import XCTest
@testable import CrownPrix_Watch_App

/// A lap's rank is worked out from the other players' times, so the result
/// screen shows it before Game Center has caught up with the lap.
@MainActor
final class LapPlacementTests: XCTestCase {
    private func entry(_ rank: Int, _ lap: TimeInterval, mine: Bool = false) -> LeaderboardEntry {
        LeaderboardEntry(rank: rank, playerName: mine ? "me" : "p\(rank)", lapTime: lap, isLocalPlayer: mine)
    }

    private func board(_ entries: [LeaderboardEntry], local: LeaderboardEntry? = nil, total: Int? = nil) -> LeaderboardData {
        LeaderboardData(topEntries: entries, localPlayer: local, totalPlayerCount: total ?? entries.count)
    }

    func testAFirstLapIsPlacedAmongOthersBeforeTheBoardHasIt() {
        let lb = board([entry(1, 78.0), entry(2, 80.0), entry(3, 82.0)])
        let placement = lb.placement(of: 81.0, fetched: 100)
        XCTAssertEqual(placement?.rank, 3)
        XCTAssertEqual(placement?.players, 4)
    }

    func testANewRecordIgnoresOurOwnOldEntry() {
        let old = entry(3, 82.0, mine: true)
        let lb = board([entry(1, 78.0), entry(2, 80.0), old, entry(4, 83.0)], local: old)
        let placement = lb.placement(of: 79.0, fetched: 100)
        XCTAssertEqual(placement?.rank, 2)
        XCTAssertEqual(placement?.players, 4)
    }

    func testASlowerLapKeepsTheBoardsRank() {
        let best = entry(2, 79.0, mine: true)
        let lb = board([entry(1, 78.0), best], local: best)
        XCTAssertEqual(lb.placement(of: 85.0, fetched: 100)?.rank, 2)
    }

    func testATieRanksBehindTheEarlierScore() {
        let lb = board([entry(1, 78.0), entry(2, 80.0)])
        XCTAssertEqual(lb.placement(of: 80.0, fetched: 100)?.rank, 3)
    }

    func testTheSlowestLapOnAWholeBoardIsLast() {
        let lb = board([entry(1, 78.0), entry(2, 80.0)])
        XCTAssertEqual(lb.placement(of: 90.0, fetched: 100)?.rank, 3)
    }

    func testALapBelowTheEntriesReadIsUnknown() {
        let lb = board([entry(1, 78.0), entry(2, 80.0)], total: 500)
        XCTAssertNil(lb.placement(of: 90.0, fetched: 2))
    }

    func testAFastestLapOnAnEmptyBoardIsFirst() {
        let placement = board([]).placement(of: 80.0, fetched: 100)
        XCTAssertEqual(placement?.rank, 1)
        XCTAssertEqual(placement?.players, 1)
    }
}

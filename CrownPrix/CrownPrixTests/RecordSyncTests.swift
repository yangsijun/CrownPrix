import XCTest
@testable import CrownPrix_Watch_App

/// The sync merge rules. The first two cases are the bug where a lap's new
/// record and rank vanished from the circuit list: the sync read Game Center
/// before it had caught up with the lap just submitted.
@MainActor
final class RecordSyncTests: XCTestCase {
    private let now = Date()
    private var justNow: Date { now.addingTimeInterval(-20) }
    private var longAgo: Date { now.addingTimeInterval(-RecordSync.catchUpWindow - 1) }

    func testAFirstRecordIsKeptWhileTheServerHasNoEntryYet() {
        XCTAssertEqual(RecordSync.decide(local: 80.123, server: nil, uploadedMs: 80123, uploadedAt: justNow, now: now), .wait)
    }

    func testANewRecordIsKeptWhileTheServerStillHasTheOldOne() {
        XCTAssertEqual(RecordSync.decide(local: 80.123, server: 81.5, uploadedMs: 80123, uploadedAt: justNow, now: now), .wait)
    }

    func testADeletionIsStillDetectedOnceTheServerHadTimeToCatchUp() {
        XCTAssertEqual(RecordSync.decide(local: 80.123, server: nil, uploadedMs: 80123, uploadedAt: longAgo, now: now), .clear)
        XCTAssertEqual(RecordSync.decide(local: 80.123, server: 81.5, uploadedMs: 80123, uploadedAt: longAgo, now: now), .adopt)
    }

    func testRecordsFromBeforeTheTimestampsCountAsSettled() {
        XCTAssertEqual(RecordSync.decide(local: 80.123, server: nil, uploadedMs: 80123, uploadedAt: nil, now: now), .clear)
    }

    func testAFasterServerRecordIsAlwaysTaken() {
        XCTAssertEqual(RecordSync.decide(local: 80.5, server: 79.9, uploadedMs: 80500, uploadedAt: justNow, now: now), .adopt)
        XCTAssertEqual(RecordSync.decide(local: nil, server: 79.9, uploadedMs: nil, uploadedAt: nil, now: now), .adopt)
    }

    func testAServerThatCaughtUpChangesNothing() {
        XCTAssertEqual(RecordSync.decide(local: 80.123, server: 80.123, uploadedMs: 80123, uploadedAt: justNow, now: now), .keep)
        // The board stores whole milliseconds: the local copy takes its value.
        XCTAssertEqual(RecordSync.decide(local: 80.1234, server: 80.123, uploadedMs: 80123, uploadedAt: justNow, now: now), .adopt)
    }

    func testARecordThatNeverReachedTheServerIsUploaded() {
        XCTAssertEqual(RecordSync.decide(local: 80.0, server: nil, uploadedMs: nil, uploadedAt: nil, now: now), .upload)
        XCTAssertEqual(RecordSync.decide(local: 80.0, server: 81.0, uploadedMs: 81000, uploadedAt: nil, now: now), .upload)
        XCTAssertEqual(RecordSync.decide(local: nil, server: nil, uploadedMs: nil, uploadedAt: nil, now: now), .keep)
    }

    func testAConfirmedSubmissionStartsTheCatchUpWindow() {
        PersistenceManager.clearAllRecords()
        XCTAssertNil(PersistenceManager.lapUploadedAt(trackId: "monaco"))
        PersistenceManager.recordUploadedLap(trackId: "monaco", ms: 80123)
        PersistenceManager.recordUploadedSector(trackId: "monaco", sector: 1, ms: 25000)
        XCTAssertLessThan(Date().timeIntervalSince(PersistenceManager.lapUploadedAt(trackId: "monaco")!), 5)
        XCTAssertNotNil(PersistenceManager.sectorUploadedAt(trackId: "monaco", sector: 1))
        PersistenceManager.clearAllRecords()
        XCTAssertNil(PersistenceManager.lapUploadedAt(trackId: "monaco"))
        XCTAssertNil(PersistenceManager.sectorUploadedAt(trackId: "monaco", sector: 1))
    }
}

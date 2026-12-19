import XCTest
@testable import CrownPrix_Watch_App

@MainActor
final class LapRecordingTests: XCTestCase {
    func testRecordsFirstArrivalAtEachPoint() throws {
        let recorder = LapRecorder(pointCount: 10)
        recorder.start()
        // One point per frame, with a reverse step that must not count twice.
        let path = [1, 2, 3, 2, 3, 4, 5, 6, 7, 8, 9, 0]
        for (frame, index) in path.enumerated() {
            recorder.update(segmentIndex: index, time: Double(frame), position: CGPoint(x: index, y: -index))
        }
        let trace = try XCTUnwrap(recorder.finish(trackId: "monza", lapTime: 11, sectorTimes: [3, 4, 4]))
        XCTAssertEqual(trace.times.count, 10)
        XCTAssertEqual(trace.times, [0, 1, 2, 5, 6, 7, 8, 9, 10, 11])
        XCTAssertEqual(trace.xs[2], 3)
        XCTAssertEqual(trace.ys[2], -3)
    }

    func testPadsSkippedPointsAtTheFinish() throws {
        let recorder = LapRecorder(pointCount: 10)
        recorder.start()
        recorder.update(segmentIndex: 4, time: 2, position: CGPoint(x: 4, y: 0))
        recorder.update(segmentIndex: 8, time: 4, position: CGPoint(x: 8, y: 0))
        let trace = try XCTUnwrap(recorder.finish(trackId: "monza", lapTime: 5, sectorTimes: [nil, nil, nil]))
        XCTAssertEqual(trace.times, [2, 2, 2, 2, 4, 4, 4, 4, 5, 5])
        XCTAssertEqual(trace.xs.last, 8)
        XCTAssertNil(recorder.finish(trackId: "monza", lapTime: 5, sectorTimes: []), "a lap is finished once")
    }

    func testNothingIsRecordedBeforeTheStart() {
        let recorder = LapRecorder(pointCount: 10)
        recorder.update(segmentIndex: 3, time: 1, position: .zero)
        XCTAssertNil(recorder.finish(trackId: "monza", lapTime: 1, sectorTimes: []))
    }

    func testTraceSurvivesJSON() throws {
        let trace = LapTrace(id: UUID(), trackId: "spa", date: Date(timeIntervalSince1970: 1000), lapTime: 90.5,
                             sectorTimes: [30, nil, 30.5], times: [1, 2], xs: [0, 1], ys: [2, 3])
        let decoded = try JSONDecoder().decode(LapTrace.self, from: JSONEncoder().encode(trace))
        XCTAssertEqual(decoded, trace)
    }

    func testKeepsTheFastestAndTheLatestLaps() {
        func lap(day: Int, time: Double) -> LapTrace {
            LapTrace(id: UUID(), trackId: "spa", date: Date(timeIntervalSince1970: Double(day) * 86_400), lapTime: time,
                     sectorTimes: [], times: [], xs: [], ys: [])
        }
        // The 15 oldest laps are the fastest, the rest only get newer.
        let old = (0..<15).map { lap(day: $0, time: 60 + Double($0)) }
        let new = (15..<100).map { lap(day: $0, time: 90) }
        let kept = LapTrace.kept(from: (old + new).shuffled())
        XCTAssertEqual(kept.map(\.id), (old.prefix(10) + new.suffix(50)).reversed().map(\.id))
        // A fast lap that is also recent takes no extra place.
        let improving = (0..<100).map { lap(day: $0, time: 200 - Double($0)) }
        XCTAssertEqual(LapTrace.kept(from: improving).count, 50)
        XCTAssertEqual(LapTrace.kept(from: old).count, 15)
    }

    func testLapKeepsTheCarItWasDrivenWith() throws {
        let car = CarStyle(body: .navy, helmet: .pink, livery: .wings, accent: .orange, number: 7)
        let recorder = LapRecorder(pointCount: 2)
        recorder.start()
        recorder.update(segmentIndex: 1, time: 1, position: .zero)
        let trace = try XCTUnwrap(recorder.finish(trackId: "spa", lapTime: 2, sectorTimes: [], car: car))
        XCTAssertEqual(try JSONDecoder().decode(LapTrace.self, from: JSONEncoder().encode(trace)).car, car)
    }

    func testLapsSavedWithoutACarStillLoad() throws {
        let old = #"{"version":1,"id":"6C0F18CF-8B9E-4856-AC9C-AB09D470E6AA","trackId":"spa","date":0,"lapTime":63.4,"sectorTimes":[17.1,null,17.3],"times":[1],"xs":[0],"ys":[0]}"#
        XCTAssertNil(try JSONDecoder().decode(LapTrace.self, from: Data(old.utf8)).car)
    }

    func testGridCameraIsBackBeforeTheFifthLight() {
        let countdown = RaceCountdown()
        XCTAssertEqual(countdown.gridCloseness, 1)
        countdown.update(deltaTime: 4.9)
        XCTAssertEqual(countdown.gridCloseness, 0)
        XCTAssertTrue(countdown.isCountingDown)
    }

    func testOnlyBodyColourIsFree() {
        let defaults = UserDefaults.standard
        let savedPro = defaults.object(forKey: "pro.active")
        let savedStyle = CarStyle.saved
        defer {
            defaults.set(savedPro, forKey: "pro.active")
            CarStyle.saved = savedStyle
        }
        CarStyle.saved = CarStyle(body: .teal, helmet: .yellow, livery: .stripe, accent: .white, number: 44)

        defaults.set(false, forKey: "pro.active")
        var free = CarStyle.standard
        free.body = .teal
        XCTAssertEqual(CarStyle.active, free)

        defaults.set(true, forKey: "pro.active")
        XCTAssertEqual(CarStyle.active, CarStyle.saved)
    }

    func testLatestGaragePickWins() throws {
        let defaults = UserDefaults.standard
        let keys = ["selectedCarColor", "carStyle.helmet", "carStyle.livery", "carStyle.accent", "carStyle.number", CarStyle.changedAtKey]
        let before = keys.map { defaults.object(forKey: $0) }
        defer { for (key, value) in zip(keys, before) { defaults.set(value, forKey: key) } }

        keys.forEach(defaults.removeObject)
        XCTAssertNil(CarStyle.syncPayload, "a device that never picked must not overwrite the other")

        // A colour from before picks were timed is sent, and loses to any timed pick.
        defaults.set("teal", forKey: "selectedCarColor")
        let untimed = try XCTUnwrap(CarStyle.syncPayload)
        XCTAssertEqual(untimed["changedAt"] as? Double, 0)
        keys.forEach(defaults.removeObject)
        CarStyle.receive(untimed)
        XCTAssertEqual(CarStyle.saved.body, .teal, "a device that never picked takes it")

        let mine = CarStyle(body: .blue, helmet: .pink, livery: .wings, accent: .orange, number: 44)
        CarStyle.saved = mine
        var other = try XCTUnwrap(CarStyle.syncPayload)
        let time = try XCTUnwrap(other["changedAt"] as? Double)
        other["body"] = "white"
        other["number"] = 0

        other["changedAt"] = time - 1
        CarStyle.receive(other)
        XCTAssertEqual(CarStyle.saved, mine, "an older pick is ignored")

        other["changedAt"] = time + 1
        CarStyle.receive(other)
        XCTAssertEqual(CarStyle.saved, CarStyle(body: .white, helmet: .pink, livery: .wings, accent: .orange, number: nil))
        XCTAssertEqual(CarStyle.syncPayload?["changedAt"] as? Double, time + 1, "keeps the time it was picked")
    }

    /// SpriteKit calls the scene's nonisolated overrides; their bodies assume
    /// the main actor. Swift 6 checks that at run time, so drive a few frames.
    func testGameSceneRunsFramesOnTheMainActor() throws {
        let scene = GameScene(size: CGSize(width: 400, height: 480))
        scene.configure(trackId: "suzuka", trackData: try TrackLoader.loadTrackData(trackId: "suzuka"))
        for frame in 0..<5 {
            scene.update(Double(frame) / 30)
            scene.didSimulatePhysics()
        }
        XCTAssertNotNil(scene.lapDetector)
        XCTAssertNotNil(CarNode.create(style: .standard).children.first)
    }
}

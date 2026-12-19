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

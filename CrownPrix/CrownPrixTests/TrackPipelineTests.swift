import CoreGraphics
import XCTest
@testable import CrownPrix_Watch_App

@MainActor
final class TrackPipelineTests: XCTestCase {

    func testAllTrackSVGsExist() {
        let bundle = Bundle.main
        for metadata in TrackRegistry.allTracks {
            let url = BundleHelper.svgURL(name: metadata.svgFilename, bundle: bundle)
            XCTAssertNotNil(url, "SVG not found: \(metadata.svgFilename)")
        }
    }

    func testParseAllTrackSVGs() throws {
        let bundle = Bundle.main
        for metadata in TrackRegistry.allTracks {
            guard let url = BundleHelper.svgURL(name: metadata.svgFilename, bundle: bundle) else {
                XCTFail("SVG not found: \(metadata.svgFilename)")
                continue
            }
            let content = try String(contentsOf: url, encoding: .utf8)
            let dAttributes = extractPathDAttributes(from: content)
            XCTAssertFalse(dAttributes.isEmpty, "No d-attribute found in \(metadata.svgFilename)")
            for dAttr in dAttributes {
                let points = try SVGTrackParser.parseSVGPathData(dAttribute: dAttr)
                XCTAssertFalse(points.isEmpty, "Empty parsed points for \(metadata.svgFilename)")
            }
        }
    }

    func testParseSuzukaSpecialCase() throws {
        let bundle = Bundle.main
        guard let metadata = TrackRegistry.track(byId: "suzuka") else {
            XCTFail("Suzuka metadata not found")
            return
        }
        guard let url = BundleHelper.svgURL(name: metadata.svgFilename, bundle: bundle) else {
            XCTFail("SVG not found: \(metadata.svgFilename)")
            return
        }
        let content = try String(contentsOf: url, encoding: .utf8)
        let dAttributes = extractPathDAttributes(from: content)
        XCTAssertEqual(dAttributes.count, 1, "Suzuka (coggs) should have 1 <path> element")
        let trackData = try TrackPreprocessor.preprocessTrack(svgContent: content, metadata: metadata)
        XCTAssertFalse(trackData.points.isEmpty)
    }


    func testParseMonacoProducesClosedPath() throws {
        let bundle = Bundle.main
        guard let metadata = TrackRegistry.track(byId: "monaco") else {
            XCTFail("Monaco metadata not found")
            return
        }
        guard let url = BundleHelper.svgURL(name: metadata.svgFilename, bundle: bundle) else {
            XCTFail("SVG not found: \(metadata.svgFilename)")
            return
        }
        let content = try String(contentsOf: url, encoding: .utf8)
        let dAttributes = extractPathDAttributes(from: content)
        XCTAssertFalse(dAttributes.isEmpty)
        let rawPoints = try SVGTrackParser.parseSVGPathData(dAttribute: dAttributes[0])
        guard let first = rawPoints.first, let last = rawPoints.last else {
            XCTFail("No points parsed")
            return
        }
        let dx = first.x - last.x
        let dy = first.y - last.y
        let dist = sqrt(dx * dx + dy * dy)
        XCTAssertLessThan(dist, 5.0, "Monaco path should be closed (first ≈ last)")
    }

    func testSamplePolylineProducesTargetPointCount() throws {
        let circlePoints = makeCircle(count: 100, radius: 100)
        let sampled = try PolylineSampler.samplePolyline(rawPoints: circlePoints, targetPointCount: 50)
        XCTAssertEqual(sampled.count, 50)
    }

    func testSamplePolylineEquidistant() throws {
        let circlePoints = makeCircle(count: 100, radius: 100)
        let sampled = try PolylineSampler.samplePolyline(rawPoints: circlePoints, targetPointCount: 50)
        var distances = [CGFloat]()
        for i in 0..<sampled.count {
            let next = (i + 1) % sampled.count
            let dx = sampled[next].x - sampled[i].x
            let dy = sampled[next].y - sampled[i].y
            distances.append(sqrt(dx * dx + dy * dy))
        }
        let avg = distances.reduce(0, +) / CGFloat(distances.count)
        for (i, d) in distances.enumerated() {
            XCTAssertLessThan(abs(d - avg) / avg, 0.1, "Segment \(i) distance \(d) deviates >10% from average \(avg)")
        }
    }

    func testPreprocessAllTracks() throws {
        let bundle = Bundle.main
        for metadata in TrackRegistry.allTracks {
            guard let url = BundleHelper.svgURL(name: metadata.svgFilename, bundle: bundle) else {
                XCTFail("SVG not found: \(metadata.svgFilename)")
                continue
            }
            let content = try String(contentsOf: url, encoding: .utf8)
            let trackData = try TrackPreprocessor.preprocessTrack(svgContent: content, metadata: metadata)
            XCTAssertFalse(trackData.points.isEmpty, "\(metadata.id): empty points")
            XCTAssertEqual(trackData.points.count, GameConfig.trackPointCount, "\(metadata.id): wrong point count")
            XCTAssertGreaterThan(trackData.totalLength, 0, "\(metadata.id): zero totalLength")
            XCTAssertEqual(trackData.startSegmentIndex, 0, "\(metadata.id): startSegmentIndex != 0")
            XCTAssertGreaterThan(trackData.roadHalfWidth, 0, "\(metadata.id): roadHalfWidth should be positive")
            XCTAssertTrue(trackData.startHeading.isFinite, "\(metadata.id): non-finite startHeading")
        }
    }

    func testAllTracksFormClosedLoops() throws {
        let bundle = Bundle.main
        for metadata in TrackRegistry.allTracks {
            guard let url = BundleHelper.svgURL(name: metadata.svgFilename, bundle: bundle) else {
                XCTFail("SVG not found: \(metadata.svgFilename)")
                continue
            }
            let content = try String(contentsOf: url, encoding: .utf8)
            let trackData = try TrackPreprocessor.preprocessTrack(svgContent: content, metadata: metadata)
            guard let first = trackData.points.first, let last = trackData.points.last else {
                XCTFail("\(metadata.id): no points")
                continue
            }
            let dx = first.x - last.x
            let dy = first.y - last.y
            let dist = sqrt(dx * dx + dy * dy)
            XCTAssertGreaterThan(dist, 1.0, "\(metadata.id): last→first distance too small (duplicate endpoint?)")
        }
    }

    func testTrackNormalization() throws {
        let bundle = Bundle.main
        for metadata in TrackRegistry.allTracks {
            guard let url = BundleHelper.svgURL(name: metadata.svgFilename, bundle: bundle) else {
                XCTFail("SVG not found: \(metadata.svgFilename)")
                continue
            }
            let content = try String(contentsOf: url, encoding: .utf8)
            let trackData = try TrackPreprocessor.preprocessTrack(svgContent: content, metadata: metadata)
            let xs = trackData.points.map(\.x)
            let ys = trackData.points.map(\.y)
            let bboxCenterX = (xs.min()! + xs.max()!) / 2
            let bboxCenterY = (ys.min()! + ys.max()!) / 2
            XCTAssertLessThan(abs(bboxCenterX), 1.0, "\(metadata.id): bounding box centerX not at origin")
            XCTAssertLessThan(abs(bboxCenterY), 1.0, "\(metadata.id): bounding box centerY not at origin")
            // SVGs are in metres; the game length follows the real lap length
            // (smoothing trims a little off the corners).
            let metres = trackData.totalLength / GameConfig.unitsPerMetre
            XCTAssertGreaterThan(metres, 3_000, "\(metadata.id): lap shorter than any real circuit")
            XCTAssertLessThan(metres, 7_100, "\(metadata.id): lap longer than any real circuit")
        }
    }

    func testTrackRegistryVisibilityByBuildConfiguration() {
        #if DEBUG
        XCTAssertEqual(TrackRegistry.allTracks.count, 29)
        XCTAssertNotNil(TrackRegistry.track(byId: "dev"))
        #else
        XCTAssertEqual(TrackRegistry.allTracks.count, 28)
        XCTAssertNil(TrackRegistry.track(byId: "dev"))
        #endif
        XCTAssertEqual(TrackRegistry.competitiveTracks.count, 28)
        XCTAssertTrue(TrackRegistry.isDevelopmentTrack("dev"))
        XCTAssertTrue(TrackRegistry.isDevelopmentLeaderboard(LeaderboardIDs.lapTime("dev")))
        for id in ["sepang", "imola", "portimao", "istanbul", "monza"] {
            XCTAssertNotNil(TrackRegistry.track(byId: id))
            XCTAssertFalse(TrackRegistry.isDevelopmentTrack(id))
            XCTAssertFalse(TrackRegistry.isDevelopmentLeaderboard(LeaderboardIDs.lapTime(id)))
        }
    }

    func testProTracksAreLockedAndOffTheChampionship() {
        let proIds = Set(TrackRegistry.allTracks.filter(\.isPro).map(\.id))
        XCTAssertEqual(proIds, ["catalunya", "zandvoort", "sepang", "imola"])
        XCTAssertEqual(TrackRegistry.championshipTracks.count, 24)
        for id in proIds {
            XCTAssertFalse(TrackRegistry.countsForChampionship(id))
        }
        XCTAssertTrue(TrackRegistry.countsForChampionship("portimao"))
        XCTAssertTrue(TrackRegistry.countsForChampionship("istanbul"))
        XCTAssertFalse(TrackRegistry.countsForChampionship("dev"))
    }

    #if DEBUG
    func testDevelopmentCircuitUsesOfflineGameCenterMocks() async throws {
        let manager = GameCenterManager()
        XCTAssertFalse(manager.isAuthenticated)
        let id = "dev"
        try await manager.submitScore(trackId: id, lapTime: 90)
        try await manager.submitSectorTimes(trackId: id, times: [30, 30, 30])
        try await manager.submitLapTimeToSupabase(trackId: id, lapTime: 90)
        let leaderboard = try await manager.loadLeaderboard(leaderboardId: LeaderboardIDs.lapTime(id), topCount: 10)
        XCTAssertFalse(leaderboard.topEntries.isEmpty)
        XCTAssertNotNil(leaderboard.localPlayer)
        let sectors = await manager.loadGlobalBestSectorTimes(trackId: id)
        XCTAssertEqual(sectors.count, 3)
        XCTAssertTrue(sectors.allSatisfy { ($0 ?? 0) > 0 })
    }
    #endif

    func testNewCircuitBundlesMatchSourceAndLoadRaceLayout() throws {
        for id in ["sepang", "imola", "portimao", "istanbul"] {
            let metadata = try XCTUnwrap(TrackRegistry.track(byId: id))
            let svgURL = try XCTUnwrap(BundleHelper.svgURL(name: metadata.svgFilename))
            let source = try String(contentsOf: svgURL, encoding: .utf8)
            let generated = try TrackPreprocessor.preprocessTrack(svgContent: source, metadata: metadata)
            let jsonURL = try XCTUnwrap(BundleHelper.trackDataURL(trackId: id))
            let bundled = try JSONDecoder().decode(TrackData.self, from: Data(contentsOf: jsonURL))
            XCTAssertEqual(bundled.points, generated.points, "\(id): stale generated JSON")
            let loaded = try TrackLoader.loadTrackData(trackId: id)
            let offset = Int(Double(GameConfig.trackPointCount) * SectorConfig.layout(for: id).startOffset)
            XCTAssertEqual(loaded.points.first, bundled.points[offset])
            XCTAssertEqual(loaded.points.count, 800)
            let sectors = SectorConfig.boundaries(for: id, segmentCount: loaded.points.count)
            XCTAssertGreaterThan(sectors[0], 0)
            XCTAssertLessThan(sectors[0], sectors[1])
            XCTAssertLessThan(sectors[1], loaded.points.count)
        }
    }

    func testAllTrackIdsUnique() {
        let ids = TrackRegistry.allTracks.map(\.id)
        XCTAssertEqual(Set(ids).count, ids.count, "Duplicate track IDs found")
    }

    func testAllLeaderboardIdsUnique() {
        let ids = TrackRegistry.allTracks.map(\.leaderboardId)
        XCTAssertEqual(Set(ids).count, ids.count, "Duplicate leaderboard IDs found")
    }

    // WARNING: This regenerates every preprocessed track JSON from SVG. It will
    // OVERWRITE manually-authored fields such as `innerBarriers` (currently in
    // monaco.json). If you run with GENERATE_TRACKS=1
    // after a track SVG changes, you must re-add the authored innerBarriers
    // (recompute via `scripts/validate_barrier.py --regen`, then confirm all
    // tracks are clean with `scripts/find_shortcuts.py`).
    func testGeneratePreprocessedJSON() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["GENERATE_TRACKS"] == "1", "Set GENERATE_TRACKS=1 to run")
        let bundle = Bundle.main
        let outputDir = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("CrownPrix Watch App/Resources/PreprocessedTracks")
        try FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        var writtenCount = 0
        for metadata in TrackRegistry.allTracks {
            guard let url = BundleHelper.svgURL(name: metadata.svgFilename, bundle: bundle) else {
                XCTFail("SVG not found: \(metadata.svgFilename)")
                continue
            }
            let content = try String(contentsOf: url, encoding: .utf8)
            let trackData = try TrackPreprocessor.preprocessTrack(svgContent: content, metadata: metadata)
            let jsonData = try encoder.encode(trackData)
            let outputURL = outputDir.appendingPathComponent("\(metadata.id).json")
            try jsonData.write(to: outputURL)
            writtenCount += 1
        }
        #if DEBUG
        XCTAssertEqual(writtenCount, 29)
        #else
        XCTAssertEqual(writtenCount, 28)
        #endif
    }

    private func makeCircle(count: Int, radius: CGFloat) -> [CGPoint] {
        (0..<count).map { i in
            let angle = 2.0 * CGFloat.pi * CGFloat(i) / CGFloat(count)
            return CGPoint(x: radius * cos(angle), y: radius * sin(angle))
        }
    }

    private func extractPathDAttributes(from svgContent: String) -> [String] {
        let pattern = #"<path[^>]*\sd="([^"]*)"[^>]*/?\s*>"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let range = NSRange(svgContent.startIndex..., in: svgContent)
        let matches = regex.matches(in: svgContent, range: range)
        return matches.compactMap { match -> String? in
            guard match.numberOfRanges >= 2,
                  let captureRange = Range(match.range(at: 1), in: svgContent) else { return nil }
            return String(svgContent[captureRange])
        }
    }
}

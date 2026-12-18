import Foundation

final class SectorDetector {
    private let boundaries: [Int]
    private let totalSegments: Int
    private(set) var currentSector: Int = 0
    private let progress: TrackProgress
    private var sectorStartTime: TimeInterval = 0
    private(set) var sectorTimes: [TimeInterval?] = [nil, nil, nil]
    private(set) var sectorColors: [SectorColor] = [.white, .white, .white]

    var onSectorComplete: ((Int, TimeInterval, SectorColor) -> Void)?

    private let trackId: String
    private var bestSectorTimes: [TimeInterval?]
    private var globalBestSectorTimes: [TimeInterval?] = [nil, nil, nil]

    init(trackId: String, segmentCount: Int) {
        self.trackId = trackId
        self.totalSegments = segmentCount
        self.boundaries = SectorConfig.boundaries(for: trackId, segmentCount: segmentCount)
        self.progress = TrackProgress(totalSegments: segmentCount)
        self.bestSectorTimes = PersistenceManager.getBestSectorTimes(trackId: trackId)
    }

    func setGlobalBestSectorTimes(_ times: [TimeInterval?]) {
        globalBestSectorTimes = times
    }

    func reloadBestSectorTimes() {
        bestSectorTimes = PersistenceManager.getBestSectorTimes(trackId: trackId)
    }

    func startRace() {
        progress.reset()
        currentSector = 0
        sectorStartTime = 0
        sectorTimes = [nil, nil, nil]
        sectorColors = [.white, .white, .white]
    }

    /// A sector ends the first time the net forward distance reaches its end.
    /// Judging by the segment's sector let a reverse crossing of a boundary
    /// complete a sector (e.g. a 0.2s sector 2 from a U-turn on the boundary).
    func update(currentSegmentIndex: Int, elapsedTime: TimeInterval) {
        progress.update(currentSegmentIndex: currentSegmentIndex)
        guard currentSector < 3 else { return }
        let sectorEnd = currentSector < 2 ? boundaries[currentSector] : totalSegments
        guard progress.distance >= sectorEnd else { return }

        let sectorTime = elapsedTime - sectorStartTime
        let completedSector = currentSector

        sectorTimes[completedSector] = sectorTime

        let color = determineSectorColor(sector: completedSector, time: sectorTime)
        sectorColors[completedSector] = color

        onSectorComplete?(completedSector, sectorTime, color)

        currentSector += 1
        sectorStartTime = elapsedTime
    }

    func saveBestSectorTimes() {
        PersistenceManager.saveBestSectorTimes(trackId: trackId, times: sectorTimes)
        bestSectorTimes = PersistenceManager.getBestSectorTimes(trackId: trackId)
    }

    func determineSectorColor(sector: Int, time: TimeInterval) -> SectorColor {
        if let global = globalBestSectorTimes[sector], time < global {
            return .purple
        }
        guard let best = bestSectorTimes[sector] else { return .green }
        if time < best { return .green }
        return .yellow
    }
}

import Combine
import Foundation

/// Laps the watch sent, kept on the iPhone for analysis. One JSON file per
/// lap under Application Support/Laps/<trackId>/<lapId>.json. Laps that are
/// neither among the fastest nor the latest of their circuit are deleted.
@MainActor
final class LapStore: ObservableObject {
    static let shared = LapStore()

    @Published private(set) var lapsByTrack: [String: [LapTrace]] = [:]

    private let root: URL

    private init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        root = base.appendingPathComponent("Laps", isDirectory: true)
        #if SCREENSHOTS
        lapsByTrack = Dictionary(grouping: ScreenshotMode.data.laps, by: \.trackId)
            .mapValues { $0.sorted { $0.date > $1.date } }
        #else
        load()
        #endif
    }

    /// Newest first.
    func laps(for trackId: String) -> [LapTrace] {
        lapsByTrack[trackId] ?? []
    }

    func fastestLap(for trackId: String) -> LapTrace? {
        laps(for: trackId).min { $0.lapTime < $1.lapTime }
    }

    /// The lap to compare against: the fastest lap, or for the fastest lap
    /// itself the next fastest one.
    func reference(for lap: LapTrace) -> LapTrace? {
        laps(for: lap.trackId)
            .filter { $0.id != lap.id }
            .min { $0.lapTime < $1.lapTime }
    }

    func add(_ trace: LapTrace) {
        // Unknown track IDs are kept: a newer watch build may add tracks.
        guard trace.times.count >= LapComparison.minimumPoints,
              trace.times.count == trace.xs.count, trace.times.count == trace.ys.count,
              !laps(for: trace.trackId).contains(where: { $0.id == trace.id }) else { return }
        do {
            let dir = root.appendingPathComponent(trace.trackId, isDirectory: true)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try JSONEncoder().encode(trace).write(to: fileURL(trace.id, trackId: trace.trackId), options: .atomic)
        } catch {
            print("[LapStore] save failed: \(error)")
            return
        }
        lapsByTrack[trace.trackId] = prune(laps(for: trace.trackId) + [trace], trackId: trace.trackId)
    }

    private func prune(_ laps: [LapTrace], trackId: String) -> [LapTrace] {
        let kept = LapTrace.kept(from: laps)
        let keptIDs = Set(kept.map(\.id))
        for lap in laps where !keptIDs.contains(lap.id) {
            try? FileManager.default.removeItem(at: fileURL(lap.id, trackId: trackId))
        }
        return kept
    }

    private func fileURL(_ id: UUID, trackId: String) -> URL {
        root.appendingPathComponent(trackId, isDirectory: true).appendingPathComponent("\(id.uuidString).json")
    }

    private func load() {
        let fm = FileManager.default
        let decoder = JSONDecoder()
        var result: [String: [LapTrace]] = [:]
        let trackDirs = (try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
        for dir in trackDirs {
            let files = (try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
            let laps = files.compactMap { url -> LapTrace? in
                guard let data = try? Data(contentsOf: url) else { return nil }
                return try? decoder.decode(LapTrace.self, from: data)
            }
            if !laps.isEmpty {
                result[dir.lastPathComponent] = prune(laps, trackId: dir.lastPathComponent)
            }
        }
        lapsByTrack = result
    }
}

import Foundation
import WatchConnectivity

/// Keeps each track's fastest trace on the watch (for the ghost car) and
/// sends every trace to the iPhone. Unsent traces wait in an outbox folder
/// until WatchConnectivity confirms the transfer.
// File and WCSession work only, so it runs off the main actor.
nonisolated enum LapTraceStore {
    static func record(_ trace: LapTrace) {
        saveIfFastest(trace)
        do {
            let data = try JSONEncoder().encode(trace)
            try data.write(to: outbox.appendingPathComponent("\(trace.id.uuidString).json"), options: .atomic)
        } catch {
            print("[LapTrace] save failed: \(error)")
        }
        flushOutbox()
    }

    static func fastestTrace(trackId: String) -> LapTrace? {
        guard let data = try? Data(contentsOf: bestURL(trackId)) else { return nil }
        return try? JSONDecoder().decode(LapTrace.self, from: data)
    }

    /// Starts a transfer for every outbox file that is not already on its way.
    static func flushOutbox() {
        let session = WCSession.default
        guard WCSession.isSupported(), session.activationState == .activated else { return }
        // Matched by the name in the metadata: the transfer's own fileURL may
        // be a system copy. The phone ignores a trace it already has.
        let sending = Set(session.outstandingFileTransfers.compactMap { $0.file.metadata?["name"] as? String })
        let files = (try? FileManager.default.contentsOfDirectory(at: outbox, includingPropertiesForKeys: nil)) ?? []
        for file in files where file.pathExtension == "json" && !sending.contains(file.lastPathComponent) {
            session.transferFile(file, metadata: ["type": "lapTrace", "name": file.lastPathComponent])
        }
    }

    static func didFinish(_ transfer: WCSessionFileTransfer, error: Error?) {
        guard transfer.file.metadata?["type"] as? String == "lapTrace" else { return }
        if let error {
            print("[LapTrace] transfer failed, will retry: \(error)")
            return
        }
        guard let name = transfer.file.metadata?["name"] as? String else { return }
        try? FileManager.default.removeItem(at: outbox.appendingPathComponent(name))
    }

    private static func saveIfFastest(_ trace: LapTrace) {
        if let best = fastestTrace(trackId: trace.trackId), best.lapTime <= trace.lapTime { return }
        do {
            try JSONEncoder().encode(trace).write(to: bestURL(trace.trackId), options: .atomic)
        } catch {
            print("[LapTrace] best save failed: \(error)")
        }
    }

    private static func bestURL(_ trackId: String) -> URL {
        directory("FastestLaps").appendingPathComponent("\(trackId).json")
    }

    private static var outbox: URL { directory("LapOutbox") }

    private static func directory(_ name: String) -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let url = base.appendingPathComponent(name, isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}

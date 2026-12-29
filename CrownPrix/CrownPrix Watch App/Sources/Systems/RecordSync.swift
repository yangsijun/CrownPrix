import Foundation

/// What a sync does with one local record (a lap or a sector) once the
/// server's record for it has been read.
enum RecordSync: Equatable {
    /// The server has not caught up with our latest submission: touch nothing.
    case wait
    /// Nothing to change.
    case keep
    /// Take the server's time: it is faster, or our faster one was deleted there.
    case adopt
    /// Ours is faster and never reached the server.
    case upload
    /// Our record was deleted server-side.
    case clear

    /// Game Center keeps answering with the old score for a while after a
    /// confirmed submission. Inside this window a slower or missing server
    /// record means "not caught up yet", not "deleted": treating it as a
    /// deletion wiped a new record right after the lap.
    static let catchUpWindow: TimeInterval = 10 * 60

    /// - Parameters:
    ///   - server: the server's time, nil when it confirmed there is no entry.
    ///   - uploadedMs: the best time we know reached the server.
    ///   - uploadedAt: when a submission was last confirmed.
    static func decide(
        local: TimeInterval?,
        server: TimeInterval?,
        uploadedMs: Int?,
        uploadedAt: Date?,
        now: Date = Date()
    ) -> RecordSync {
        let catchingUp = uploadedAt.map { now.timeIntervalSince($0) < catchUpWindow } ?? false
        guard let server else {
            if uploadedMs != nil { return catchingUp ? .wait : .clear }
            return local == nil ? .keep : .upload
        }
        let serverMs = Int((server * 1000).rounded())
        if let uploadedMs, serverMs > uploadedMs {
            return catchingUp ? .wait : .adopt
        }
        guard let local else { return .adopt }
        if server < local { return .adopt }
        return Int(local * 1000) < serverMs ? .upload : .keep
    }
}

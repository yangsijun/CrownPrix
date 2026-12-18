import Foundation

/// A WatchConnectivity message or context. WatchConnectivity only carries
/// property-list values (strings, numbers, dates, data, arrays, dictionaries),
/// which nobody mutates after the dictionary is built, so it is safe to hand
/// one across actors.
nonisolated struct WCPayload: @unchecked Sendable {
    let value: [String: Any]
}

/// The reply handler WatchConnectivity passes with a message. Apple allows
/// calling it from any thread, once.
nonisolated struct WCReply: @unchecked Sendable {
    let send: ([String: Any]) -> Void
}

import Foundation

enum SyncState: Equatable, Sendable {
    case idle(lastSync: Date?)
    case syncing
    /// No connection (or the server is unreachable). Retried when connectivity returns.
    case offline
    /// A transient problem (e.g. server error). Retried automatically with back-off.
    case failed(String)
}

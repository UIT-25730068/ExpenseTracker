import Foundation
import Network

protocol ConnectivityMonitor: Sendable {
    /// Emits the current reachability first, then every change (`true` = online).
    func updates() -> AsyncStream<Bool>
}

final class NWPathConnectivityMonitor: ConnectivityMonitor {
    func updates() -> AsyncStream<Bool> {
        AsyncStream { continuation in
            let monitor = NWPathMonitor()
            monitor.pathUpdateHandler = { path in
                continuation.yield(path.status == .satisfied)
            }
            monitor.start(queue: DispatchQueue(label: "ExpenseTracker.connectivity"))
            continuation.onTermination = { _ in monitor.cancel() }
        }
    }
}

import Foundation

/// Runs `sync()` on the repositories whenever it makes sense and tells the UI what is going on.
/// - requests are coalesced: callers that arrive during a run join it and trigger one follow-up pass
/// - connectivity changes (NWPathMonitor) trigger a run as soon as the network is back
/// - transient failures are retried with back-off (5 s, 15 s, 45 s, 2 min)
actor SyncEngine: SyncService {
    private let categories: CategoryRepository
    private let expenses: ExpenseRepository
    private let monitor: ConnectivityMonitor

    private var state: SyncState = .idle(lastSync: nil)
    private var subscribers: [UUID: AsyncStream<SyncState>.Continuation] = [:]
    private var runTask: Task<Void, Never>?
    private var monitorTask: Task<Void, Never>?
    private var retryTask: Task<Void, Never>?
    private var needsRerun = false
    private var isOnline = true
    private var attempt = 0
    private var lastSync: Date?

    private static let backoffSeconds: [UInt64] = [5, 15, 45, 120]

    init(categories: CategoryRepository, expenses: ExpenseRepository, monitor: ConnectivityMonitor) {
        self.categories = categories
        self.expenses = expenses
        self.monitor = monitor
    }

    // MARK: SyncService

    func updates() -> AsyncStream<SyncState> {
        let (stream, continuation) = AsyncStream<SyncState>.makeStream()
        let id = UUID()
        subscribers[id] = continuation
        continuation.yield(state)
        continuation.onTermination = { [weak self] _ in
            Task { await self?.removeSubscriber(id) }
        }
        return stream
    }

    func currentState() -> SyncState { state }

    func start() {
        guard monitorTask == nil else { return }
        let updates = monitor.updates()
        monitorTask = Task { [weak self] in
            for await online in updates {
                await self?.connectivityChanged(online)
            }
        }
    }

    func stop() async {
        monitorTask?.cancel()
        monitorTask = nil
        retryTask?.cancel()
        retryTask = nil
        let running = runTask
        running?.cancel()
        await running?.value
        attempt = 0
        lastSync = nil
        needsRerun = false
        publish(.idle(lastSync: nil))
    }

    func requestSync() async {
        if let running = runTask {
            needsRerun = true
            await running.value
            return
        }
        let task = Task { await self.performRuns() }
        runTask = task
        await task.value
    }

    // MARK: Internals

    private func removeSubscriber(_ id: UUID) {
        subscribers[id] = nil
    }

    private func connectivityChanged(_ online: Bool) async {
        isOnline = online
        if online {
            await requestSync()
        } else {
            publish(.offline)
        }
    }

    private func performRuns() async {
        repeat {
            needsRerun = false
            await runOnce()
        } while needsRerun && !Task.isCancelled
        runTask = nil
    }

    private func runOnce() async {
        guard isOnline else {
            publish(.offline)
            return
        }
        publish(.syncing)

        var failure: Error?
        do { try await categories.sync() } catch { failure = error }
        do { try await expenses.sync() } catch { failure = failure ?? error }
        if Task.isCancelled { return }

        guard let failure else {
            attempt = 0
            retryTask?.cancel()
            lastSync = Date()
            publish(.idle(lastSync: lastSync))
            return
        }
        handle(failure)
    }

    private func handle(_ error: Error) {
        switch DomainError(error) {
        case .sessionExpired:
            // The API client already posted .sessionExpired; the session layer signs the user out.
            publish(.idle(lastSync: lastSync))
        case .offline:
            publish(.offline)
            scheduleRetry()
        case let other:
            publish(.failed(other.userMessage))
            scheduleRetry()
        }
    }

    private func scheduleRetry() {
        retryTask?.cancel()
        let seconds = Self.backoffSeconds[min(attempt, Self.backoffSeconds.count - 1)]
        attempt += 1
        retryTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: seconds * 1_000_000_000)
            guard !Task.isCancelled else { return }
            await self?.requestSync()
        }
    }

    private func publish(_ newState: SyncState) {
        state = newState
        for continuation in subscribers.values { continuation.yield(newState) }
    }
}

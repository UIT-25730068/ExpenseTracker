import Foundation

protocol AuthRepository: Sendable {
    func register(email: String, password: String) async throws -> User
    func login(email: String, password: String) async throws -> User
    /// Validates the stored token. Offline → falls back to the cached profile. `nil` = signed out.
    func currentUser() async throws -> User?
    func logout() async
}

protocol CategoryRepository: Sendable {
    /// Local (offline-first). Seeds the predefined categories on first launch.
    func categories() async throws -> [ExpenseCategory]
    /// Stored locally and queued for upload (works offline).
    func create(_ category: ExpenseCategory) async throws
    /// Needs a connection. Expenses in the category are moved to `reassignTo`.
    func delete(id: UUID, reassignTo: UUID?) async throws
    /// Push pending categories, then pull the server's list.
    func sync() async throws
}

protocol ExpenseRepository: Sendable {
    func expenses(matching filter: ExpenseFilter) async throws -> [Expense]
    /// Create or edit; written locally and queued. Upload happens in `sync()`.
    func save(_ expense: Expense) async throws
    func delete(id: UUID) async throws
    /// Push pending local changes, then pull remote changes (delta).
    func sync() async throws
}

/// Orchestrates synchronization: coalesces requests, watches connectivity, retries with back-off.
protocol SyncService: Sendable {
    /// Emits the current state immediately, then every change.
    func updates() async -> AsyncStream<SyncState>
    /// Runs a sync (joining one already in progress) and returns when it has finished.
    func requestSync() async
    func start() async
    func stop() async
}

/// Clears everything stored for the signed-in user (on logout) so accounts never see each other's data.
protocol LocalDataCleaner: Sendable {
    func wipe() async
}

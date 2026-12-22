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
    func refresh() async throws
}

protocol ExpenseRepository: Sendable {
    func expenses(matching filter: ExpenseFilter) async throws -> [Expense]
    /// Create or edit; written locally first, pushed when possible.
    func save(_ expense: Expense) async throws
    func delete(id: UUID) async throws
    /// Push pending local changes, then pull remote changes (delta).
    func sync() async throws
}

/// Clears everything stored for the signed-in user (on logout) so accounts never see each other's data.
protocol LocalDataCleaner: Sendable {
    func wipe() async
}

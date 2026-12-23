import Foundation
import ExpenseTrackerShared

/// Offline-first: the UI only ever reads the local store. Writes land locally first (queued) and are
/// uploaded by `sync()`; remote changes are merged in with delta sync (`updatedSince`).
final class ExpenseRepositoryImpl: ExpenseRepository {
    private let api: APIClient
    private let store: LocalStore

    init(api: APIClient, store: LocalStore) {
        self.api = api
        self.store = store
    }

    func expenses(matching filter: ExpenseFilter) async throws -> [Expense] {
        filter.apply(to: try await store.visibleExpenses())
    }

    func save(_ expense: Expense) async throws {
        try await store.saveLocally(expense)
    }

    func delete(id: UUID) async throws {
        try await store.markPendingDelete(id: id)
    }

    /// Push first (so local edits are not overwritten), then pull. The first failure is reported
    /// after both halves had their chance to run.
    func sync() async throws {
        var failure: Error?
        do {
            try await pushPending()
        } catch {
            failure = error
        }
        do {
            let query = ExpenseListQuery(updatedSince: await store.checkpoint(), includeDeleted: true)
            let dtos = try await api.send(.expenses(query), as: [ExpenseDTO].self)
            try await store.apply(remote: dtos)
        } catch {
            failure = failure ?? error
        }
        if let failure { throw DomainError(failure) }
    }

    /// Uploads queued changes in order.
    /// - offline / signed out: stop, keep the queue
    /// - 4xx: the server rejected this row → mark it `failed` (shown to the user, not retried)
    /// - 5xx and other transient errors: keep queued, report after the loop so the engine backs off
    private func pushPending() async throws {
        let blockedCategories = try await store.pendingCategoryIDs()
        var transientError: Error?

        for item in try await store.pendingExpenses() {
            // Its category has not reached the server yet; uploading now would be rejected.
            if blockedCategories.contains(item.categoryID) { continue }
            do {
                switch item.syncStatus {
                case .pendingUpsert:
                    let dto = try await api.send(try .upsertExpense(UpsertExpenseRequest(expense: item)),
                                                 as: ExpenseDTO.self)
                    try await store.markSynced(id: item.id, pushedVersion: item.updatedAt, serverUpdatedAt: dto.updatedAt)
                case .pendingDelete:
                    do {
                        try await api.send(.deleteExpense(id: item.id))
                    } catch APIError.http(let status, _) where status == 404 {
                        // Already gone on the server: that is the desired end state.
                    }
                    try await store.removeRecord(id: item.id)
                case .synced, .failed:
                    break
                }
            } catch let error as APIError {
                switch error {
                case .transport, .unauthorized:
                    throw error
                case .http(let status, let message) where (400..<500).contains(status):
                    try await store.markFailed(id: item.id,
                                               message: message ?? "The server rejected this change (\(status)).")
                default:
                    transientError = transientError ?? error
                }
            }
        }
        if let transientError { throw transientError }
    }
}

import Foundation
import ExpenseTrackerShared

/// Offline-first: the UI only ever reads the local store. Writes land locally first and are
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
        await pushPending() // best effort; failures stay queued
    }

    func delete(id: UUID) async throws {
        try await store.markPendingDelete(id: id)
        await pushPending()
    }

    func sync() async throws {
        await pushPending()
        do {
            let query = ExpenseListQuery(updatedSince: await store.checkpoint(), includeDeleted: true)
            let dtos = try await api.send(.expenses(query), as: [ExpenseDTO].self)
            try await store.apply(remote: dtos)
        } catch {
            throw DomainError(error)
        }
    }

    /// Uploads queued changes in order. Offline → stop and keep the queue; other per-item failures
    /// are skipped so one bad row cannot block the rest.
    private func pushPending() async {
        guard let pending = try? await store.pendingExpenses() else { return }
        for item in pending {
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
                case .synced:
                    break
                }
            } catch APIError.transport {
                return
            } catch {
                continue
            }
        }
    }
}

import Foundation
import ExpenseTrackerShared

final class CategoryRepositoryImpl: CategoryRepository {
    private let api: APIClient
    private let store: LocalStore

    init(api: APIClient, store: LocalStore) {
        self.api = api
        self.store = store
    }

    func categories() async throws -> [ExpenseCategory] {
        try await store.categories()
    }

    func create(_ category: ExpenseCategory) async throws {
        try await store.saveCategoryLocally(category)
    }

    func delete(id: UUID, reassignTo: UUID?) async throws {
        do {
            do {
                try await api.send(.deleteCategory(id: id, reassignTo: reassignTo))
            } catch APIError.http(let status, _) where status == 404 {
                // Never reached the server (created offline) or already deleted: nothing to do remotely.
            } catch APIError.http(let status, _) where status == 409 && reassignTo == nil {
                throw DomainError.conflict("This category is still used by expenses. Choose another category to move them to.")
            }
            if let target = reassignTo { try await store.reassignExpenses(from: id, to: target) }
            try await store.removeCategory(id: id)
        } catch {
            throw DomainError(error)
        }
    }

    func sync() async throws {
        do {
            try await pushPending()
            let dtos = try await api.send(.categories, as: [CategoryDTO].self)
            try await store.replaceCategories(dtos.map(ExpenseCategory.init(dto:)))
        } catch {
            throw DomainError(error)
        }
    }

    private func pushPending() async throws {
        for category in try await store.pendingCategories() {
            do {
                _ = try await api.send(try .upsertCategory(UpsertCategoryRequest(category: category)), as: CategoryDTO.self)
                try await store.markCategorySynced(id: category.id)
            } catch APIError.http(let status, let message) where (400..<500).contains(status) && status != 401 {
                // Rejected (e.g. the name is already taken on the server): drop the local copy and
                // move its expenses to "Others" so nothing is lost, then tell the user.
                try await store.reassignExpenses(from: category.id, to: DefaultCategories.others.id)
                try await store.removeCategory(id: category.id)
                throw DomainError.conflict("Category \"\(category.name)\" was rejected (\(message ?? "HTTP \(status)")). Its expenses were moved to Others.")
            }
        }
    }
}

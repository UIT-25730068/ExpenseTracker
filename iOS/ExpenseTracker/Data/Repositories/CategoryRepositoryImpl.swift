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

    func refresh() async throws {
        do {
            let dtos = try await api.send(.categories, as: [CategoryDTO].self)
            try await store.replaceCategories(dtos.map(ExpenseCategory.init(dto:)))
        } catch {
            throw DomainError(error)
        }
    }
}

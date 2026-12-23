import Foundation
import ExpenseTrackerShared

extension Endpoint {
    static func register(_ body: RegisterRequest) throws -> Endpoint {
        try .json(.post, "auth/register", body, requiresAuth: false)
    }

    static func login(_ body: LoginRequest) throws -> Endpoint {
        try .json(.post, "auth/login", body, requiresAuth: false)
    }

    static let me = Endpoint(method: .get, path: "me")
    static let categories = Endpoint(method: .get, path: "categories")

    /// `POST /categories` is idempotent on the client-generated id (safe to retry after going offline).
    static func upsertCategory(_ body: UpsertCategoryRequest) throws -> Endpoint {
        try .json(.post, "categories", body)
    }

    static func deleteCategory(id: UUID, reassignTo: UUID?) -> Endpoint {
        Endpoint(method: .delete, path: "categories/\(id.uuidString)",
                 queryItems: reassignTo.map { [URLQueryItem(name: "reassignTo", value: $0.uuidString)] } ?? [])
    }

    static func expenses(_ query: ExpenseListQuery) -> Endpoint {
        Endpoint(method: .get, path: "expenses", queryItems: query.queryItems)
    }

    /// `POST /expenses` is idempotent on the client-generated id, so it doubles as "upsert" for sync retries.
    static func upsertExpense(_ body: UpsertExpenseRequest) throws -> Endpoint {
        try .json(.post, "expenses", body)
    }

    static func deleteExpense(id: UUID) -> Endpoint {
        Endpoint(method: .delete, path: "expenses/\(id.uuidString)")
    }
}

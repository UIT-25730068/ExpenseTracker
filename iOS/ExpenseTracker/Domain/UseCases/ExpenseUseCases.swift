import Foundation

struct GetExpensesUseCase: Sendable {
    let expenses: ExpenseRepository
    func callAsFunction(_ filter: ExpenseFilter) async throws -> [Expense] {
        try await expenses.expenses(matching: filter)
    }
}

struct GetCategoriesUseCase: Sendable {
    let categories: CategoryRepository
    func callAsFunction() async throws -> [ExpenseCategory] { try await categories.categories() }
}

/// Categories first so every expense has its category locally before expenses are merged.
struct SyncUseCase: Sendable {
    let categories: CategoryRepository
    let expenses: ExpenseRepository
    func callAsFunction() async throws {
        try await categories.refresh()
        try await expenses.sync()
    }
}

struct DeleteExpenseUseCase: Sendable {
    let expenses: ExpenseRepository
    func callAsFunction(id: UUID) async throws { try await expenses.delete(id: id) }
}

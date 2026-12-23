import Foundation
import ExpenseTrackerShared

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

struct SaveExpenseUseCase: Sendable {
    let expenses: ExpenseRepository

    @discardableResult
    func callAsFunction(_ draft: ExpenseDraft) async throws -> Expense {
        let errors = ExpenseValidator.validate(draft)
        guard errors.isEmpty, let amount = draft.amount, let categoryID = draft.categoryID else {
            throw DomainError.invalidInput(errors)
        }
        let notes = draft.notes.trimmingCharacters(in: .whitespacesAndNewlines)
        let expense = Expense(id: draft.id ?? UUID(),
                              title: draft.title.trimmingCharacters(in: .whitespacesAndNewlines),
                              amount: amount,
                              date: draft.date,
                              categoryID: categoryID,
                              location: draft.location,
                              notes: notes.isEmpty ? nil : notes,
                              updatedAt: Date(),
                              syncStatus: .pendingUpsert)
        try await expenses.save(expense)
        return expense
    }
}

struct DeleteExpenseUseCase: Sendable {
    let expenses: ExpenseRepository
    func callAsFunction(id: UUID) async throws { try await expenses.delete(id: id) }
}

struct CreateCategoryUseCase: Sendable {
    let categories: CategoryRepository

    func callAsFunction(name: String, icon: String, colorHex: String) async throws -> ExpenseCategory {
        let issues = ValidationRules.validateCategory(name: name, icon: icon, colorHex: colorHex)
        guard issues.isEmpty else { throw DomainError.validation(issues) }

        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let existing = try await categories.categories()
        if existing.contains(where: { $0.name.compare(trimmed, options: .caseInsensitive) == .orderedSame }) {
            throw DomainError.conflict("A category named \"\(trimmed)\" already exists.")
        }
        let category = ExpenseCategory(id: UUID(), name: trimmed, icon: icon, colorHex: colorHex.uppercased(),
                                       isDefault: false, syncStatus: .pendingUpsert)
        try await categories.create(category)
        return category
    }
}

struct DeleteCategoryUseCase: Sendable {
    let categories: CategoryRepository

    func callAsFunction(_ category: ExpenseCategory, reassignTo: UUID?) async throws {
        guard !category.isDefault else {
            throw DomainError.conflict("Predefined categories can't be deleted.")
        }
        try await categories.delete(id: category.id, reassignTo: reassignTo)
    }
}

struct RequestSyncUseCase: Sendable {
    let sync: SyncService
    func callAsFunction() async { await sync.requestSync() }
}

struct ObserveSyncStateUseCase: Sendable {
    let sync: SyncService
    func callAsFunction() async -> AsyncStream<SyncState> { await sync.updates() }
}

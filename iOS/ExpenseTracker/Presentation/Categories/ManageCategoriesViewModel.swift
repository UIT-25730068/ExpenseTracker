import Foundation
import Observation

@MainActor
@Observable
final class ManageCategoriesViewModel {
    private(set) var allCategories: [ExpenseCategory] = []
    private(set) var usage: [UUID: Int] = [:]
    private(set) var isWorking = false
    /// Set when the category is in use and the user has to pick where its expenses go.
    var pendingDeletion: ExpenseCategory?
    var errorMessage: String?

    private let getCategories: GetCategoriesUseCase
    private let getExpenses: GetExpensesUseCase
    private let deleteCategory: DeleteCategoryUseCase
    private let onChanged: @MainActor () async -> Void

    init(getCategories: GetCategoriesUseCase, getExpenses: GetExpensesUseCase,
         deleteCategory: DeleteCategoryUseCase, onChanged: @escaping @MainActor () async -> Void) {
        self.getCategories = getCategories
        self.getExpenses = getExpenses
        self.deleteCategory = deleteCategory
        self.onChanged = onChanged
    }

    var customCategories: [ExpenseCategory] { allCategories.filter { !$0.isDefault } }

    var reassignOptions: [ExpenseCategory] {
        allCategories.filter { $0.id != pendingDeletion?.id }
    }

    func usageCount(for category: ExpenseCategory) -> Int { usage[category.id, default: 0] }

    func load() async {
        allCategories = (try? await getCategories()) ?? []
        let expenses = (try? await getExpenses(ExpenseFilter())) ?? []
        usage = Dictionary(grouping: expenses, by: \.categoryID).mapValues(\.count)
    }

    func requestDelete(_ category: ExpenseCategory) async {
        if usageCount(for: category) == 0 {
            await delete(category, reassignTo: nil)
        } else {
            pendingDeletion = category
        }
    }

    func delete(_ category: ExpenseCategory, reassignTo: UUID?) async {
        pendingDeletion = nil
        isWorking = true
        defer { isWorking = false }
        do {
            try await deleteCategory(category, reassignTo: reassignTo)
            await load()
            await onChanged()
        } catch {
            errorMessage = error.userMessage
        }
    }
}

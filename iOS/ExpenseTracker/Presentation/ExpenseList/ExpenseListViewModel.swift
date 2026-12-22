import Foundation
import Observation
import ExpenseTrackerShared

@MainActor
@Observable
final class ExpenseListViewModel {
    private(set) var expenses: [Expense] = []
    private(set) var categoriesByID: [UUID: ExpenseCategory] = [:]
    private(set) var isSyncing = false
    private(set) var isOffline = false
    private(set) var hasLoaded = false

    var searchText = ""
    var sort: ExpenseSort = .dateDesc
    var pendingDeletion: Expense?
    var errorMessage: String?

    private let getExpenses: GetExpensesUseCase
    private let getCategories: GetCategoriesUseCase
    private let sync: SyncUseCase
    private let deleteExpense: DeleteExpenseUseCase

    init(getExpenses: GetExpensesUseCase, getCategories: GetCategoriesUseCase,
         sync: SyncUseCase, deleteExpense: DeleteExpenseUseCase) {
        self.getExpenses = getExpenses
        self.getCategories = getCategories
        self.sync = sync
        self.deleteExpense = deleteExpense
    }

    var filter: ExpenseFilter {
        ExpenseFilter(searchText: searchText, sort: sort)
    }

    var totalAmount: Int64 { expenses.reduce(0) { $0 + $1.amount } }
    var isFiltering: Bool { !searchText.trimmingCharacters(in: .whitespaces).isEmpty }

    func category(for expense: Expense) -> ExpenseCategory? {
        categoriesByID[expense.categoryID]
    }

    /// Show what is stored locally immediately, then sync in the background.
    func load() async {
        await reload()
        await synchronize()
    }

    func refresh() async {
        await synchronize()
    }

    func reload() async {
        do {
            if let categories = try? await getCategories() {
                categoriesByID = Dictionary(uniqueKeysWithValues: categories.map { ($0.id, $0) })
            }
            expenses = try await getExpenses(filter)
        } catch {
            errorMessage = error.userMessage
        }
        hasLoaded = true
    }

    func delete(_ expense: Expense) async {
        pendingDeletion = nil
        do {
            try await deleteExpense(id: expense.id)
            await reload()
        } catch {
            errorMessage = error.userMessage
        }
    }

    private func synchronize() async {
        guard !isSyncing else { return }
        isSyncing = true
        defer { isSyncing = false }
        do {
            try await sync()
            isOffline = false
        } catch DomainError.offline {
            isOffline = true // keep showing local data; not an error dialog
        } catch DomainError.sessionExpired {
            // SessionViewModel signs the user out via the .sessionExpired notification.
        } catch {
            errorMessage = error.userMessage
        }
        await reload()
    }
}

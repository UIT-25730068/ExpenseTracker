import Foundation
import Observation
import ExpenseTrackerShared

@MainActor
@Observable
final class ExpenseListViewModel {
    private(set) var expenses: [Expense] = []
    private(set) var sections: [ExpenseSection] = []
    private(set) var categories: [ExpenseCategory] = []
    private(set) var syncState: SyncState = .idle(lastSync: nil)
    private(set) var hasLoaded = false

    var searchText = ""
    var filter = ExpenseFilter()
    var datePreset: DatePreset = .all
    var selection: UUID?
    var pendingDeletion: Expense?
    var errorMessage: String?

    private var categoriesByID: [UUID: ExpenseCategory] = [:]
    private var reloadToken = 0

    private let getExpenses: GetExpensesUseCase
    private let getCategories: GetCategoriesUseCase
    private let deleteExpense: DeleteExpenseUseCase
    private let requestSync: RequestSyncUseCase
    private let observeSyncState: ObserveSyncStateUseCase

    init(getExpenses: GetExpensesUseCase, getCategories: GetCategoriesUseCase, deleteExpense: DeleteExpenseUseCase,
         requestSync: RequestSyncUseCase, observeSyncState: ObserveSyncStateUseCase) {
        self.getExpenses = getExpenses
        self.getCategories = getCategories
        self.deleteExpense = deleteExpense
        self.requestSync = requestSync
        self.observeSyncState = observeSyncState
    }

    // MARK: Derived state

    /// Filter criteria + the live search text.
    var activeFilter: ExpenseFilter {
        var combined = filter
        combined.searchText = searchText
        return combined
    }

    var isFiltering: Bool {
        !searchText.trimmingCharacters(in: .whitespaces).isEmpty || filter.activeCriteriaCount > 0
    }

    var totalAmount: Int64 { expenses.reduce(0) { $0 + $1.amount } }
    var pendingCount: Int { expenses.filter { $0.syncStatus == .pendingUpsert }.count }
    var failedCount: Int { expenses.filter { $0.syncStatus == .failed }.count }

    var selectedExpense: Expense? {
        guard let selection else { return nil }
        return expenses.first { $0.id == selection }
    }

    func category(for expense: Expense) -> ExpenseCategory? {
        categoriesByID[expense.categoryID]
    }

    // MARK: Loading & syncing

    /// Show what is stored locally immediately, then sync in the background.
    func load() async {
        await reload()
        await requestSync()
    }

    func refresh() async {
        await requestSync()
    }

    /// Mirrors the sync engine's state; reloads the local list whenever a sync round ends.
    func observeSync() async {
        let stream = await observeSyncState()
        for await state in stream {
            syncState = state
            if state != .syncing { await reload() }
        }
    }

    func reload() async {
        reloadToken += 1
        let token = reloadToken
        do {
            let loadedCategories = try? await getCategories()
            let result = try await getExpenses(activeFilter)
            guard token == reloadToken else { return } // a newer reload is already running
            if let loadedCategories {
                categories = loadedCategories
                categoriesByID = Dictionary(uniqueKeysWithValues: loadedCategories.map { ($0.id, $0) })
            }
            expenses = result
            let sort = activeFilter.sort
            sections = ExpenseSection.make(from: result, groupByDay: sort == .dateDesc || sort == .dateAsc)
        } catch {
            errorMessage = error.userMessage
        }
        hasLoaded = true
    }

    // MARK: Actions

    func apply(filter newFilter: ExpenseFilter, preset: DatePreset) {
        var updated = newFilter
        updated.sort = filter.sort // sorting is changed from the toolbar menu
        filter = updated
        datePreset = preset
    }

    func clearFilters() {
        filter = ExpenseFilter(sort: filter.sort)
        datePreset = .all
        searchText = ""
    }

    func delete(_ expense: Expense) async {
        pendingDeletion = nil
        do {
            try await deleteExpense(id: expense.id)
            if selection == expense.id { selection = nil }
            await reload()
            Task { await requestSync() }
        } catch {
            errorMessage = error.userMessage
        }
    }

    func expenseSaved() async {
        await reload()
        Task { await requestSync() }
    }

    func categoriesChanged() async {
        await reload()
        Task { await requestSync() }
    }
}

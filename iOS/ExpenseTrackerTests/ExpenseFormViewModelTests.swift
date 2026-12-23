import XCTest
@testable import ExpenseTracker

@MainActor
final class ExpenseFormViewModelTests: XCTestCase {
    private var expenses: ExpenseRepositoryMock!
    private var categories: CategoryRepositoryMock!
    private var savedCount = 0

    override func setUp() async throws {
        expenses = ExpenseRepositoryMock()
        categories = CategoryRepositoryMock()
        savedCount = 0
    }

    private func makeViewModel(editing expense: Expense? = nil) -> ExpenseFormViewModel {
        ExpenseFormViewModel(
            editing: expense,
            getCategories: GetCategoriesUseCase(categories: categories),
            saveExpense: SaveExpenseUseCase(expenses: expenses),
            makeNewCategoryViewModel: { [categories] in
                NewCategoryViewModel(createCategory: CreateCategoryUseCase(categories: categories!))
            },
            onSaved: { [unowned self] in self.savedCount += 1 })
    }

    func testNewFormPreselectsTheFirstCategoryAndIsNotDirty() async {
        let vm = makeViewModel()
        await vm.loadCategories()
        XCTAssertEqual(vm.categoryID, categories.stored.first?.id)
        XCTAssertFalse(vm.hasChanges)
    }

    func testTypingAnAmountFormatsItAndMarksTheFormDirty() async {
        let vm = makeViewModel()
        await vm.loadCategories()
        vm.amountText = "1250000"
        vm.amountTextChanged()
        XCTAssertEqual(vm.amountText, "1.250.000")
        XCTAssertTrue(vm.hasChanges)
    }

    func testSavingAnIncompleteFormShowsFieldErrorsAndStoresNothing() async {
        let vm = makeViewModel()
        await vm.loadCategories()
        let saved = await vm.save()

        XCTAssertFalse(saved)
        XCTAssertNotNil(vm.errors[.title])
        XCTAssertNotNil(vm.errors[.amount])
        XCTAssertTrue(expenses.stored.isEmpty)
        XCTAssertEqual(savedCount, 0)
    }

    func testEditingAFieldClearsItsError() async {
        let vm = makeViewModel()
        await vm.loadCategories()
        _ = await vm.save()
        XCTAssertNotNil(vm.errors[.title])
        vm.clearError(.title)
        XCTAssertNil(vm.errors[.title])
    }

    func testSavingAValidFormStoresItAndNotifiesTheList() async {
        let vm = makeViewModel()
        await vm.loadCategories()
        vm.title = "Cà phê"
        vm.amountText = "35.000"
        let saved = await vm.save()

        XCTAssertTrue(saved)
        XCTAssertEqual(expenses.stored.first?.title, "Cà phê")
        XCTAssertEqual(expenses.stored.first?.amount, 35_000)
        XCTAssertEqual(savedCount, 1)
    }

    func testEditingPrefillsTheForm() async {
        let existing = makeExpense(title: "Phở", amount: 65_000)
        let vm = makeViewModel(editing: existing)
        XCTAssertTrue(vm.isEditing)
        XCTAssertEqual(vm.title, "Phở")
        XCTAssertEqual(vm.amountText, "65.000")
        XCTAssertFalse(vm.hasChanges)
    }

    func testCreatingACategoryFromTheFormSelectsIt() async {
        let vm = makeViewModel()
        await vm.loadCategories()
        let created = ExpenseCategory(id: UUID(), name: "Pets", icon: "pawprint.fill", colorHex: "#FF3B30",
                                      isDefault: false, syncStatus: .pendingUpsert)
        vm.categoryCreated(created)
        XCTAssertEqual(vm.categoryID, created.id)
        XCTAssertTrue(vm.categories.contains { $0.id == created.id })
    }
}

@MainActor
final class ExpenseListViewModelTests: XCTestCase {
    private func makeViewModel(expenses: ExpenseRepositoryMock, sync: SyncServiceMock = SyncServiceMock())
        -> ExpenseListViewModel {
        ExpenseListViewModel(
            getExpenses: GetExpensesUseCase(expenses: expenses),
            getCategories: GetCategoriesUseCase(categories: CategoryRepositoryMock()),
            deleteExpense: DeleteExpenseUseCase(expenses: expenses),
            requestSync: RequestSyncUseCase(sync: sync),
            observeSyncState: ObserveSyncStateUseCase(sync: sync))
    }

    func testLoadShowsLocalDataAndRequestsASync() async {
        let repo = ExpenseRepositoryMock()
        repo.stored = [makeExpense(title: "Phở", amount: 60_000), makeExpense(title: "Grab", amount: 40_000)]
        let sync = SyncServiceMock()
        let vm = makeViewModel(expenses: repo, sync: sync)

        await vm.load()

        XCTAssertEqual(vm.expenses.count, 2)
        XCTAssertEqual(vm.totalAmount, 100_000)
        XCTAssertEqual(sync.requestCount, 1)
        XCTAssertTrue(vm.hasLoaded)
    }

    func testSearchNarrowsTheList() async {
        let repo = ExpenseRepositoryMock()
        repo.stored = [makeExpense(title: "Phở bò"), makeExpense(title: "Grab")]
        let vm = makeViewModel(expenses: repo)
        await vm.reload()

        vm.searchText = "pho"
        await vm.reload()
        XCTAssertEqual(vm.expenses.map(\.title), ["Phở bò"])
    }

    func testSortingByAmountUsesASingleSection() async {
        let repo = ExpenseRepositoryMock()
        repo.stored = [makeExpense(title: "a", amount: 1, daysAgo: 0), makeExpense(title: "b", amount: 9, daysAgo: 5)]
        let vm = makeViewModel(expenses: repo)

        vm.filter.sort = .amountDesc
        await vm.reload()
        XCTAssertEqual(vm.sections.count, 1)
        XCTAssertEqual(vm.expenses.map(\.title), ["b", "a"])

        vm.filter.sort = .dateDesc
        await vm.reload()
        XCTAssertEqual(vm.sections.count, 2, "date sorting groups per day")
    }

    func testDeleteRemovesTheRowClearsSelectionAndSyncs() async {
        let repo = ExpenseRepositoryMock()
        let doomed = makeExpense(title: "Delete me")
        repo.stored = [doomed, makeExpense(title: "Keep")]
        let sync = SyncServiceMock()
        let vm = makeViewModel(expenses: repo, sync: sync)
        await vm.reload()
        vm.selection = doomed.id

        await vm.delete(doomed)

        XCTAssertEqual(vm.expenses.map(\.title), ["Keep"])
        XCTAssertNil(vm.selection)
        let synced = await waitUntil { sync.requestCount >= 1 }
        XCTAssertTrue(synced)
    }

    func testFilterSummaryAndClearing() async {
        let repo = ExpenseRepositoryMock()
        let vm = makeViewModel(expenses: repo)
        var filter = ExpenseFilter()
        filter.minAmount = 10_000
        vm.apply(filter: filter, preset: .all)
        XCTAssertTrue(vm.isFiltering)

        vm.clearFilters()
        XCTAssertFalse(vm.isFiltering)
        XCTAssertEqual(vm.filter.activeCriteriaCount, 0)
    }
}

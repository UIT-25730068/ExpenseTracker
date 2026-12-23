import SwiftUI
import ExpenseTrackerShared

/// Split view: list on the left (sidebar), details on the right. On iPhone it collapses into a stack.
@MainActor
struct ExpenseListView: View {
    @State private var viewModel: ExpenseListViewModel
    @State private var formRoute: FormRoute?
    @State private var showFilters = false
    @State private var showCategories = false

    let container: AppContainer
    let user: User
    let onSignOut: () -> Void

    private enum FormRoute: Identifiable {
        case new
        case edit(Expense)

        var id: String {
            switch self {
            case .new: return "new"
            case .edit(let expense): return expense.id.uuidString
            }
        }

        var expense: Expense? {
            if case .edit(let expense) = self { return expense }
            return nil
        }
    }

    init(viewModel: ExpenseListViewModel, container: AppContainer, user: User, onSignOut: @escaping () -> Void) {
        _viewModel = State(initialValue: viewModel)
        self.container = container
        self.user = user
        self.onSignOut = onSignOut
    }

    var body: some View {
        @Bindable var vm = viewModel

        NavigationSplitView {
            sidebar
        } detail: {
            detail
        }
        .task { await vm.load() }
        .task { await vm.observeSync() }
        .sheet(item: $formRoute) { route in
            ExpenseFormView(viewModel: container.makeExpenseFormViewModel(editing: route.expense) {
                await viewModel.expenseSaved()
            })
        }
        .sheet(isPresented: $showFilters) {
            FilterView(filter: viewModel.filter, preset: viewModel.datePreset, categories: viewModel.categories) { filter, preset in
                viewModel.apply(filter: filter, preset: preset)
            }
        }
        .sheet(isPresented: $showCategories) {
            ManageCategoriesView(viewModel: container.makeManageCategoriesViewModel {
                await viewModel.categoriesChanged()
            })
        }
        .confirmationDialog(
            "Delete this expense?",
            isPresented: Binding(get: { vm.pendingDeletion != nil },
                                 set: { if !$0 { vm.pendingDeletion = nil } }),
            titleVisibility: .visible,
            presenting: vm.pendingDeletion
        ) { expense in
            Button("Delete", role: .destructive) { Task { await vm.delete(expense) } }
        } message: { expense in
            Text("\(expense.title) · \(CurrencyFormatter.string(from: expense.amount))")
        }
        .alert("Something went wrong", isPresented: Binding(get: { vm.errorMessage != nil },
                                                            set: { if !$0 { vm.errorMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(vm.errorMessage ?? "")
        }
    }

    // MARK: Sidebar

    private var sidebar: some View {
        @Bindable var vm = viewModel

        return List(selection: $vm.selection) {
            if !vm.expenses.isEmpty {
                SummaryRow(count: vm.expenses.count, total: vm.totalAmount, isFiltering: vm.isFiltering) {
                    vm.clearFilters()
                }
            }
            ForEach(vm.sections) { section in
                Section {
                    ForEach(section.expenses) { expense in row(expense) }
                } header: {
                    if let title = section.title {
                        HStack {
                            Text(title)
                            Spacer()
                            Text(CurrencyFormatter.string(from: section.total)).monospacedDigit()
                        }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .overlay { emptyState }
        .navigationTitle("Expenses")
        .searchable(text: $vm.searchText, prompt: "Search title, notes, place")
        .refreshable { await vm.refresh() }
        .onChange(of: vm.activeFilter) { Task { await vm.reload() } }
        .safeAreaInset(edge: .top, spacing: 0) {
            SyncBanner(state: vm.syncState, pendingCount: vm.pendingCount, failedCount: vm.failedCount)
        }
        .toolbar {
            ToolbarItem(placement: .topBarLeading) { accountMenu }
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button { showFilters = true } label: {
                    Label("Filter", systemImage: vm.filter.activeCriteriaCount > 0
                          ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                }
                sortMenu
                Button { formRoute = .new } label: { Label("Add Expense", systemImage: "plus") }
            }
        }
    }

    private func row(_ expense: Expense) -> some View {
        ExpenseRow(expense: expense, category: viewModel.category(for: expense))
            .tag(expense.id)
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                Button(role: .destructive) { viewModel.pendingDeletion = expense } label: {
                    Label("Delete", systemImage: "trash")
                }
            }
            .swipeActions(edge: .leading) {
                Button { formRoute = .edit(expense) } label: { Label("Edit", systemImage: "pencil") }
                    .tint(.blue)
            }
    }

    @ViewBuilder
    private var emptyState: some View {
        if viewModel.expenses.isEmpty {
            if !viewModel.searchText.trimmingCharacters(in: .whitespaces).isEmpty {
                ContentUnavailableView.search(text: viewModel.searchText)
            } else if viewModel.filter.activeCriteriaCount > 0 {
                ContentUnavailableView("No matching expenses", systemImage: "line.3.horizontal.decrease.circle",
                                       description: Text("Try changing or clearing the filters."))
            } else if viewModel.hasLoaded {
                ContentUnavailableView {
                    Label("No expenses yet", systemImage: "tray")
                } description: {
                    Text("Add your first expense to get started.")
                } actions: {
                    Button("Add Expense") { formRoute = .new }.buttonStyle(.borderedProminent)
                }
            } else {
                ProgressView()
            }
        }
    }

    private var sortMenu: some View {
        @Bindable var vm = viewModel
        return Menu {
            Picker("Sort by", selection: $vm.filter.sort) {
                ForEach(ExpenseSort.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            .pickerStyle(.inline)
        } label: {
            Label("Sort", systemImage: "arrow.up.arrow.down")
        }
    }

    private var accountMenu: some View {
        Menu {
            Section(user.email) {
                Button("Manage Categories", systemImage: "square.grid.2x2") { showCategories = true }
                Button("Sign Out", systemImage: "rectangle.portrait.and.arrow.right", role: .destructive, action: onSignOut)
            }
        } label: {
            Label("Account", systemImage: "person.crop.circle")
        }
    }

    // MARK: Detail

    @ViewBuilder
    private var detail: some View {
        if let expense = viewModel.selectedExpense {
            ExpenseDetailView(expense: expense,
                              category: viewModel.category(for: expense),
                              onEdit: { formRoute = .edit(expense) },
                              onDelete: { viewModel.pendingDeletion = expense })
        } else {
            ContentUnavailableView("Select an expense", systemImage: "list.bullet.rectangle")
        }
    }
}

extension ExpenseSort {
    var title: String {
        switch self {
        case .dateDesc: return "Newest first"
        case .dateAsc: return "Oldest first"
        case .amountDesc: return "Amount: high to low"
        case .amountAsc: return "Amount: low to high"
        case .titleAsc: return "Title A–Z"
        }
    }
}

private struct SummaryRow: View {
    let count: Int
    let total: Int64
    let isFiltering: Bool
    let onClear: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("\(count) expense\(count == 1 ? "" : "s")").foregroundStyle(.secondary)
                Spacer()
                Text(CurrencyFormatter.string(from: total)).font(.title3.bold()).monospacedDigit()
            }
            if isFiltering {
                Button("Clear filters", systemImage: "xmark.circle.fill", action: onClear)
                    .font(.footnote)
                    .buttonStyle(.borderless)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

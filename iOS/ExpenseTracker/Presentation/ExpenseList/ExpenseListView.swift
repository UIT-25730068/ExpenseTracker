import SwiftUI
import ExpenseTrackerShared

@MainActor
struct ExpenseListView: View {
    @State private var viewModel: ExpenseListViewModel
    let user: User
    let onSignOut: () -> Void

    init(viewModel: ExpenseListViewModel, user: User, onSignOut: @escaping () -> Void) {
        _viewModel = State(initialValue: viewModel)
        self.user = user
        self.onSignOut = onSignOut
    }

    var body: some View {
        @Bindable var vm = viewModel

        NavigationStack {
            List {
                if !vm.expenses.isEmpty {
                    Section {
                        ForEach(vm.expenses) { expense in
                            ExpenseRow(expense: expense, category: vm.category(for: expense))
                                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                    Button(role: .destructive) {
                                        vm.pendingDeletion = expense
                                    } label: {
                                        Label("Delete", systemImage: "trash")
                                    }
                                }
                        }
                    } header: {
                        TotalHeader(total: vm.totalAmount, count: vm.expenses.count)
                    }
                }
            }
            .listStyle(.insetGrouped)
            .overlay { emptyState }
            .navigationTitle("Expenses")
            .searchable(text: $vm.searchText, prompt: "Search title, notes, place")
            .refreshable { await vm.refresh() }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { accountMenu }
                ToolbarItem(placement: .topBarTrailing) { sortMenu }
            }
            .safeAreaInset(edge: .top) {
                if vm.isOffline { OfflineBanner() }
            }
            .task { await vm.load() }
            .onChange(of: vm.searchText) { Task { await vm.reload() } }
            .onChange(of: vm.sort) { Task { await vm.reload() } }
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
    }

    @ViewBuilder
    private var emptyState: some View {
        if viewModel.expenses.isEmpty {
            if viewModel.isFiltering {
                ContentUnavailableView.search(text: viewModel.searchText)
            } else if viewModel.hasLoaded && !viewModel.isSyncing {
                ContentUnavailableView("No expenses yet", systemImage: "tray",
                                       description: Text("Pull down to refresh. Adding expenses arrives with the form screen."))
            } else {
                ProgressView()
            }
        }
    }

    private var sortMenu: some View {
        @Bindable var vm = viewModel
        return Menu {
            Picker("Sort by", selection: $vm.sort) {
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
                Button("Sign Out", systemImage: "rectangle.portrait.and.arrow.right", role: .destructive, action: onSignOut)
            }
        } label: {
            Label("Account", systemImage: "person.crop.circle")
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

private struct TotalHeader: View {
    let total: Int64
    let count: Int

    var body: some View {
        HStack {
            Text("\(count) expense\(count == 1 ? "" : "s")")
            Spacer()
            Text(CurrencyFormatter.string(from: total)).monospacedDigit()
        }
        .font(.subheadline.weight(.semibold))
        .textCase(nil)
        .accessibilityElement(children: .combine)
    }
}

private struct OfflineBanner: View {
    var body: some View {
        Label("Offline — showing saved data", systemImage: "wifi.slash")
            .font(.footnote.weight(.medium))
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity)
            .background(.orange.opacity(0.2))
    }
}

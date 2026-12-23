import SwiftUI

@MainActor
struct ManageCategoriesView: View {
    @State private var viewModel: ManageCategoriesViewModel
    @Environment(\.dismiss) private var dismiss

    init(viewModel: ManageCategoriesViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        @Bindable var vm = viewModel

        NavigationStack {
            List {
                if vm.customCategories.isEmpty {
                    ContentUnavailableView("No custom categories", systemImage: "square.grid.2x2",
                                           description: Text("Create one from the category picker when adding an expense."))
                        .listRowBackground(Color.clear)
                } else {
                    Section {
                        ForEach(vm.customCategories) { category in
                            HStack(spacing: 12) {
                                CategoryBadge(category: category, size: 32)
                                VStack(alignment: .leading) {
                                    Text(category.name)
                                    Text(usageText(vm.usageCount(for: category))).font(.footnote).foregroundStyle(.secondary)
                                }
                                Spacer()
                            }
                            .swipeActions(edge: .trailing) {
                                Button(role: .destructive) {
                                    Task { await vm.requestDelete(category) }
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                        }
                    } footer: {
                        Text("Swipe to delete. Deleting a category needs an internet connection.")
                    }
                }
            }
            .navigationTitle("Categories")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .overlay { if vm.isWorking { ProgressView() } }
            .task { await vm.load() }
            .confirmationDialog(
                "Move expenses to…",
                isPresented: Binding(get: { vm.pendingDeletion != nil }, set: { if !$0 { vm.pendingDeletion = nil } }),
                titleVisibility: .visible,
                presenting: vm.pendingDeletion
            ) { category in
                ForEach(vm.reassignOptions) { option in
                    Button(option.name) { Task { await vm.delete(category, reassignTo: option.id) } }
                }
            } message: { category in
                Text("\"\(category.name)\" is used by \(usageText(vm.usageCount(for: category))). Choose where they should go.")
            }
            .alert("Couldn't delete category", isPresented: Binding(get: { vm.errorMessage != nil },
                                                                    set: { if !$0 { vm.errorMessage = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(vm.errorMessage ?? "")
            }
        }
    }

    private func usageText(_ count: Int) -> String {
        count == 1 ? "1 expense" : "\(count) expenses"
    }
}

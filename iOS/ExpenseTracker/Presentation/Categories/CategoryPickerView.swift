import SwiftUI

/// Pushed from the expense form: pick a category or create a new one.
struct CategoryPickerView: View {
    let categories: [ExpenseCategory]
    @Binding var selection: UUID?
    let makeNewCategoryViewModel: @MainActor () -> NewCategoryViewModel
    let onCreated: (ExpenseCategory) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var showNewCategory = false

    var body: some View {
        List {
            Section("Predefined") {
                ForEach(categories.filter(\.isDefault)) { row($0) }
            }
            Section("Custom") {
                ForEach(categories.filter { !$0.isDefault }) { row($0) }
                Button { showNewCategory = true } label: {
                    Label("New Category…", systemImage: "plus.circle.fill")
                }
            }
        }
        .navigationTitle("Category")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showNewCategory) {
            NewCategoryView(viewModel: makeNewCategoryViewModel()) { created in
                onCreated(created)
                dismiss()
            }
        }
    }

    private func row(_ category: ExpenseCategory) -> some View {
        Button {
            selection = category.id
            dismiss()
        } label: {
            HStack(spacing: 12) {
                CategoryBadge(category: category, size: 32)
                Text(category.name).foregroundStyle(.primary)
                if category.syncStatus != .synced {
                    Image(systemName: "arrow.triangle.2.circlepath").font(.caption).foregroundStyle(.orange)
                        .accessibilityLabel("Waiting to sync")
                }
                Spacer()
                if category.id == selection {
                    Image(systemName: "checkmark").foregroundStyle(.tint)
                }
            }
        }
    }
}

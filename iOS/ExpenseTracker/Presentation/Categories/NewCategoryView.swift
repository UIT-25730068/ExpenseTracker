import SwiftUI

@MainActor
struct NewCategoryView: View {
    @State private var viewModel: NewCategoryViewModel
    let onCreated: (ExpenseCategory) -> Void
    @Environment(\.dismiss) private var dismiss

    init(viewModel: NewCategoryViewModel, onCreated: @escaping (ExpenseCategory) -> Void) {
        _viewModel = State(initialValue: viewModel)
        self.onCreated = onCreated
    }

    var body: some View {
        @Bindable var vm = viewModel

        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 12) {
                        CategoryBadge(icon: vm.icon, colorHex: vm.colorHex, size: 44)
                        TextField("Category name", text: $vm.name)
                            .onChange(of: vm.name) { vm.clearError() }
                    }
                    if let message = vm.errorMessage {
                        Text(message).font(.footnote).foregroundStyle(.red)
                    }
                }

                Section("Icon") {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 48))], spacing: 12) {
                        ForEach(NewCategoryViewModel.icons, id: \.self) { icon in
                            Button { vm.icon = icon } label: {
                                Image(systemName: icon)
                                    .font(.title3)
                                    .frame(width: 44, height: 44)
                                    .background(icon == vm.icon ? Color(hex: vm.colorHex).opacity(0.25) : Color.clear,
                                                in: RoundedRectangle(cornerRadius: 10))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(icon.replacingOccurrences(of: ".", with: " "))
                            .accessibilityAddTraits(icon == vm.icon ? .isSelected : [])
                        }
                    }
                    .padding(.vertical, 4)
                }

                Section("Color") {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 44))], spacing: 12) {
                        ForEach(NewCategoryViewModel.colors, id: \.self) { hex in
                            Button { vm.colorHex = hex } label: {
                                Circle()
                                    .fill(Color(hex: hex))
                                    .frame(width: 34, height: 34)
                                    .overlay {
                                        if hex == vm.colorHex {
                                            Image(systemName: "checkmark").font(.footnote.bold()).foregroundStyle(.white)
                                        }
                                    }
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Color \(hex)")
                            .accessibilityAddTraits(hex == vm.colorHex ? .isSelected : [])
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
            .navigationTitle("New Category")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    if vm.isSaving {
                        ProgressView()
                    } else {
                        Button("Add") {
                            Task {
                                if let created = await vm.save() {
                                    onCreated(created)
                                    dismiss()
                                }
                            }
                        }
                    }
                }
            }
        }
        .presentationDetents([.large])
    }
}

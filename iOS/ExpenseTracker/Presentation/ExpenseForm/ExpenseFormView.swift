import SwiftUI
import ExpenseTrackerShared

@MainActor
struct ExpenseFormView: View {
    @State private var viewModel: ExpenseFormViewModel
    @State private var showLocationPicker = false
    @State private var showDiscardDialog = false
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focus: ExpenseField?

    init(viewModel: ExpenseFormViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        @Bindable var vm = viewModel

        NavigationStack {
            Form {
                if let message = vm.formError {
                    Section {
                        Label(message, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red)
                    }
                }

                Section("What was it for?") {
                    TextField("Title", text: $vm.title)
                        .focused($focus, equals: .title)
                        .submitLabel(.next)
                        .onSubmit { focus = .amount }
                        .onChange(of: vm.title) { vm.clearError(.title) }
                    fieldError(.title)
                }

                Section("Amount (VND)") {
                    HStack {
                        TextField("0", text: $vm.amountText)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .focused($focus, equals: .amount)
                            .onChange(of: vm.amountText) { vm.amountTextChanged() }
                        Text("₫").foregroundStyle(.secondary)
                    }
                    fieldError(.amount)
                }

                Section {
                    DatePicker("Date", selection: $vm.date, displayedComponents: .date)
                        .onChange(of: vm.date) { vm.clearError(.date) }
                    fieldError(.date)
                } footer: {
                    if vm.isFutureDated {
                        Text("This date is in the future, so it is saved as a planned expense.")
                    }
                }

                Section {
                    NavigationLink {
                        CategoryPickerView(categories: vm.categories,
                                           selection: $vm.categoryID,
                                           makeNewCategoryViewModel: vm.makeNewCategoryViewModel,
                                           onCreated: { vm.categoryCreated($0) })
                    } label: {
                        HStack {
                            Text("Category")
                            Spacer()
                            if let category = vm.category {
                                CategoryBadge(category: category, size: 24)
                                Text(category.name).foregroundStyle(.secondary)
                            } else {
                                Text("Choose").foregroundStyle(.secondary)
                            }
                        }
                    }
                    fieldError(.category)
                }

                Section("Location") {
                    if let location = vm.location {
                        HStack(alignment: .top) {
                            Image(systemName: "mappin.circle.fill").foregroundStyle(.red)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(location.name)
                                if let address = location.address {
                                    Text(address).font(.footnote).foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            Button { vm.location = nil } label: {
                                Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                            }
                            .buttonStyle(.borderless)
                            .accessibilityLabel("Remove location")
                        }
                        Button("Change location") { showLocationPicker = true }
                    } else {
                        Button { showLocationPicker = true } label: {
                            Label("Add location", systemImage: "mappin.and.ellipse")
                        }
                    }
                    fieldError(.location)
                }

                Section {
                    TextField("Notes (optional)", text: $vm.notes, axis: .vertical)
                        .lineLimit(3...6)
                        .focused($focus, equals: .notes)
                        .onChange(of: vm.notes) { vm.clearError(.notes) }
                    fieldError(.notes)
                } header: {
                    Text("Notes")
                } footer: {
                    Text("\(vm.notes.count)/\(ValidationRules.maxNotesLength)")
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
            .navigationTitle(vm.isEditing ? "Edit Expense" : "New Expense")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        if vm.hasChanges { showDiscardDialog = true } else { dismiss() }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if vm.isSaving {
                        ProgressView()
                    } else {
                        Button("Save") {
                            focus = nil
                            Task { if await vm.save() { dismiss() } }
                        }
                    }
                }
            }
            .confirmationDialog("Discard changes?", isPresented: $showDiscardDialog, titleVisibility: .visible) {
                Button("Discard Changes", role: .destructive) { dismiss() }
                Button("Keep Editing", role: .cancel) {}
            }
            .sheet(isPresented: $showLocationPicker) {
                LocationPickerView(initial: vm.location) { chosen in
                    vm.location = chosen
                    vm.clearError(.location)
                }
            }
            .task { await vm.loadCategories() }
            .onAppear { if !vm.isEditing { focus = .title } }
        }
        .interactiveDismissDisabled(viewModel.hasChanges)
    }

    @ViewBuilder
    private func fieldError(_ field: ExpenseField) -> some View {
        if let message = viewModel.errors[field] {
            Text(message).font(.footnote).foregroundStyle(.red)
        }
    }
}

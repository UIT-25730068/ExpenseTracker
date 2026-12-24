import SwiftUI

/// Category / date / amount filters. Works on a draft; nothing changes until "Apply".
struct FilterView: View {
    let categories: [ExpenseCategory]
    let onApply: (ExpenseFilter, DatePreset) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var selectedCategories: Set<UUID>
    @State private var preset: DatePreset
    @State private var customFrom: Date
    @State private var customTo: Date
    @State private var minText: String
    @State private var maxText: String
    private let base: ExpenseFilter

    init(filter: ExpenseFilter, preset: DatePreset, categories: [ExpenseCategory],
         onApply: @escaping (ExpenseFilter, DatePreset) -> Void) {
        base = filter
        self.categories = categories
        self.onApply = onApply
        _selectedCategories = State(initialValue: filter.categoryIDs)
        _preset = State(initialValue: preset)
        _customFrom = State(initialValue: filter.from ?? Calendar.current.startOfDay(for: Date()))
        _customTo = State(initialValue: filter.to ?? Date())
        _minText = State(initialValue: filter.minAmount.map { AmountFormatter.text(for: $0) } ?? "")
        _maxText = State(initialValue: filter.maxAmount.map { AmountFormatter.text(for: $0) } ?? "")
    }

    private var amountRangeError: String? {
        if let low = AmountFormatter.parse(minText), let high = AmountFormatter.parse(maxText), low > high {
            return "The minimum can't be higher than the maximum."
        }
        return nil
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Categories") {
                    ForEach(categories) { category in
                        Button {
                            if selectedCategories.contains(category.id) {
                                selectedCategories.remove(category.id)
                            } else {
                                selectedCategories.insert(category.id)
                            }
                        } label: {
                            HStack(spacing: 12) {
                                CategoryBadge(category: category, size: 28)
                                Text(category.name).foregroundStyle(.primary)
                                Spacer()
                                if selectedCategories.contains(category.id) {
                                    Image(systemName: "checkmark").foregroundStyle(.tint)
                                }
                            }
                        }
                        .accessibilityAddTraits(selectedCategories.contains(category.id) ? .isSelected : [])
                    }
                }

                Section("Date") {
                    Picker("Period", selection: $preset) {
                        ForEach(DatePreset.allCases) { Text($0.title).tag($0) }
                    }
                    if preset == .custom {
                        DatePicker("From", selection: $customFrom, displayedComponents: .date)
                        DatePicker("To", selection: $customTo, displayedComponents: .date)
                    }
                }

                Section {
                    amountField("Minimum", text: $minText)
                    amountField("Maximum", text: $maxText)
                } header: {
                    Text("Amount (VND)")
                } footer: {
                    if let message = amountRangeError { Text(message).foregroundStyle(.red) }
                }
            }
            .navigationTitle("Filters")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .bottomBar) { Button("Reset", role: .destructive, action: reset) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Apply", action: apply).disabled(amountRangeError != nil)
                }
            }
        }
        .presentationDetents([.large])
    }

    private func amountField(_ title: String, text: Binding<String>) -> some View {
        HStack {
            Text(title)
            TextField("No limit", text: text)
                .keyboardType(.numberPad)
                .multilineTextAlignment(.trailing)
                .onChange(of: text.wrappedValue) {
                    let formatted = AmountFormatter.reformat(text.wrappedValue)
                    if formatted != text.wrappedValue { text.wrappedValue = formatted }
                }
        }
    }

    private func reset() {
        selectedCategories = []
        preset = .all
        minText = ""
        maxText = ""
    }

    private func apply() {
        var filter = base
        filter.categoryIDs = selectedCategories
        switch preset {
        case .all:
            filter.from = nil
            filter.to = nil
        case .custom:
            let range = DatePreset.dayRange(from: customFrom, to: customTo)
            filter.from = range?.lowerBound
            filter.to = range?.upperBound
        default:
            let range = preset.range()
            filter.from = range?.lowerBound
            filter.to = range?.upperBound
        }
        filter.minAmount = AmountFormatter.parse(minText)
        filter.maxAmount = AmountFormatter.parse(maxText)
        onApply(filter, preset)
        dismiss()
    }
}

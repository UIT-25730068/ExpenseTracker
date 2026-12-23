import Foundation
import Observation

@MainActor
@Observable
final class ExpenseFormViewModel {
    private struct Snapshot: Equatable {
        var title: String
        var amountDigits: String
        var date: Date
        var categoryID: UUID?
        var location: ExpenseLocation?
        var notes: String
    }

    let editingID: UUID?
    var title: String
    var amountText: String
    var date: Date
    var categoryID: UUID?
    var location: ExpenseLocation?
    var notes: String

    private(set) var categories: [ExpenseCategory] = []
    private(set) var errors: [ExpenseField: String] = [:]
    private(set) var formError: String?
    private(set) var isSaving = false

    let makeNewCategoryViewModel: @MainActor () -> NewCategoryViewModel

    private var initial: Snapshot
    private let getCategories: GetCategoriesUseCase
    private let saveExpense: SaveExpenseUseCase
    private let onSaved: @MainActor () async -> Void

    init(editing expense: Expense?,
         getCategories: GetCategoriesUseCase,
         saveExpense: SaveExpenseUseCase,
         makeNewCategoryViewModel: @escaping @MainActor () -> NewCategoryViewModel,
         onSaved: @escaping @MainActor () async -> Void) {
        let startDate = expense?.date ?? Date()
        editingID = expense?.id
        title = expense?.title ?? ""
        amountText = expense.map { AmountFormatter.text(for: $0.amount) } ?? ""
        date = startDate
        categoryID = expense?.categoryID
        location = expense?.location
        notes = expense?.notes ?? ""
        initial = Snapshot(title: expense?.title ?? "",
                           amountDigits: expense.map { String($0.amount) } ?? "",
                           date: startDate,
                           categoryID: expense?.categoryID,
                           location: expense?.location,
                           notes: expense?.notes ?? "")
        self.getCategories = getCategories
        self.saveExpense = saveExpense
        self.makeNewCategoryViewModel = makeNewCategoryViewModel
        self.onSaved = onSaved
    }

    // MARK: Derived state

    var isEditing: Bool { editingID != nil }
    var category: ExpenseCategory? { categories.first { $0.id == categoryID } }
    var isFutureDated: Bool { date > Date() }

    var hasChanges: Bool { snapshot != initial }

    private var snapshot: Snapshot {
        Snapshot(title: title, amountDigits: AmountFormatter.digits(amountText), date: date,
                 categoryID: categoryID, location: location, notes: notes)
    }

    // MARK: Actions

    func loadCategories() async {
        guard let loaded = try? await getCategories() else { return }
        categories = loaded
        if categoryID == nil, let first = loaded.first {
            // New expense: start with a sensible default instead of an empty choice.
            categoryID = first.id
            initial.categoryID = first.id
        }
    }

    func categoryCreated(_ created: ExpenseCategory) {
        categories.append(created)
        categories.sort { ($0.isDefault ? 0 : 1, $0.name) < ($1.isDefault ? 0 : 1, $1.name) }
        categoryID = created.id
        errors[.category] = nil
    }

    /// Keeps the amount field formatted ("1.250.000") while the user types or pastes.
    func amountTextChanged() {
        let formatted = AmountFormatter.reformat(amountText)
        if formatted != amountText { amountText = formatted }
        errors[.amount] = nil
    }

    func clearError(_ field: ExpenseField) {
        errors[field] = nil
    }

    /// Returns `true` when the expense was stored (the form can close).
    func save() async -> Bool {
        formError = nil
        let draft = ExpenseDraft(id: editingID, title: title, amount: AmountFormatter.parse(amountText),
                                 date: date, categoryID: categoryID, location: location, notes: notes)
        errors = ExpenseValidator.validate(draft)
        guard errors.isEmpty else { return false }

        isSaving = true
        defer { isSaving = false }
        do {
            try await saveExpense(draft)
            await onSaved()
            return true
        } catch DomainError.invalidInput(let fields) {
            errors = fields
            return false
        } catch {
            formError = error.userMessage
            return false
        }
    }
}

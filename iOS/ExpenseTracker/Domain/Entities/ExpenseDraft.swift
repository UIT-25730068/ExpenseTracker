import Foundation
import ExpenseTrackerShared

enum ExpenseField: Hashable, Sendable {
    case title, amount, date, category, location, notes
}

/// What the add/edit form hands to the domain layer.
struct ExpenseDraft: Sendable {
    /// `nil` → a new expense.
    var id: UUID?
    var title: String
    /// `nil` when the amount text is empty or not a number.
    var amount: Int64?
    var date: Date
    var categoryID: UUID?
    var location: ExpenseLocation?
    var notes: String
}

enum ExpenseValidator {
    /// Field → message; empty means valid. Uses the same rules as the server (shared package).
    static func validate(_ draft: ExpenseDraft, now: Date = Date()) -> [ExpenseField: String] {
        var errors: [ExpenseField: String] = [:]

        let issues = ValidationRules.validateExpense(
            title: draft.title,
            amount: draft.amount ?? 1, // missing amount is reported separately below
            date: draft.date,
            notes: draft.notes.isEmpty ? nil : draft.notes,
            location: draft.location.map {
                LocationDTO(name: $0.name, latitude: $0.latitude, longitude: $0.longitude, address: $0.address)
            },
            now: now)

        for issue in issues {
            switch issue {
            case .titleEmpty, .titleTooLong: errors[.title] = errors[.title] ?? issue.message
            case .amountNotPositive, .amountTooLarge: errors[.amount] = errors[.amount] ?? issue.message
            case .dateOutOfRange: errors[.date] = issue.message
            case .notesTooLong: errors[.notes] = issue.message
            case .locationInvalid: errors[.location] = issue.message
            default: break
            }
        }
        if draft.amount == nil { errors[.amount] = "Enter a valid amount." }
        if draft.categoryID == nil { errors[.category] = "Choose a category." }
        return errors
    }
}

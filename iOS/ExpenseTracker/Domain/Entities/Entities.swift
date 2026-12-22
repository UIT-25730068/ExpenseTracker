import Foundation
import ExpenseTrackerShared

struct User: Equatable, Sendable, Codable {
    let id: UUID
    let email: String
}

struct ExpenseCategory: Identifiable, Equatable, Hashable, Sendable {
    let id: UUID
    var name: String
    /// SF Symbol name
    var icon: String
    var colorHex: String
    var isDefault: Bool
}

struct ExpenseLocation: Equatable, Hashable, Sendable {
    var name: String
    var latitude: Double
    var longitude: Double
    var address: String?
}

enum SyncStatus: String, Sendable {
    case synced
    case pendingUpsert
    case pendingDelete
}

struct Expense: Identifiable, Equatable, Sendable {
    let id: UUID
    var title: String
    /// Whole VND.
    var amount: Int64
    var date: Date
    var categoryID: UUID
    var location: ExpenseLocation?
    var notes: String?
    var updatedAt: Date
    var syncStatus: SyncStatus
}

/// Pure, testable filtering + sorting. Applied in memory over the local store (offline-first).
struct ExpenseFilter: Equatable, Sendable {
    var searchText: String = ""
    var categoryIDs: Set<UUID> = []
    var from: Date?
    var to: Date?
    var minAmount: Int64?
    var maxAmount: Int64?
    var sort: ExpenseSort = .dateDesc

    func matches(_ expense: Expense) -> Bool {
        if !categoryIDs.isEmpty, !categoryIDs.contains(expense.categoryID) { return false }
        if let from, expense.date < from { return false }
        if let to, expense.date > to { return false }
        if let minAmount, expense.amount < minAmount { return false }
        if let maxAmount, expense.amount > maxAmount { return false }
        let term = Self.fold(searchText.trimmingCharacters(in: .whitespacesAndNewlines))
        if !term.isEmpty {
            let haystack = [expense.title, expense.notes, expense.location?.name]
                .compactMap { $0 }
                .map(Self.fold)
            if !haystack.contains(where: { $0.contains(term) }) { return false }
        }
        return true
    }

    func apply(to expenses: [Expense]) -> [Expense] {
        expenses.filter(matches).sorted { lhs, rhs in
            switch sort {
            case .dateDesc: return (lhs.date, lhs.updatedAt) > (rhs.date, rhs.updatedAt)
            case .dateAsc: return (lhs.date, lhs.updatedAt) < (rhs.date, rhs.updatedAt)
            case .amountDesc: return lhs.amount != rhs.amount ? lhs.amount > rhs.amount : lhs.date > rhs.date
            case .amountAsc: return lhs.amount != rhs.amount ? lhs.amount < rhs.amount : lhs.date > rhs.date
            case .titleAsc:
                let order = lhs.title.localizedStandardCompare(rhs.title)
                return order != .orderedSame ? order == .orderedAscending : lhs.date > rhs.date
            }
        }
    }

    /// Case- and diacritic-insensitive, so "pho" finds "Phở".
    private static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
    }
}

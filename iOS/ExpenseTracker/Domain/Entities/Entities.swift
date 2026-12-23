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
    /// `.pendingUpsert` for a custom category created offline that has not reached the server yet.
    var syncStatus: SyncStatus = .synced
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
    /// The server rejected this change (4xx). It is not retried until the user edits or discards it.
    case failed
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
    /// Why the server rejected the last upload (only meaningful when `syncStatus == .failed`).
    var syncError: String? = nil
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

    /// Number of active filter criteria (search text and sort order are not counted).
    var activeCriteriaCount: Int {
        (categoryIDs.isEmpty ? 0 : 1)
            + (from != nil || to != nil ? 1 : 0)
            + (minAmount != nil || maxAmount != nil ? 1 : 0)
    }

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

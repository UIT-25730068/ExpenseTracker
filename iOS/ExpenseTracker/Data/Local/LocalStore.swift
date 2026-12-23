import Foundation
import SwiftData
import ExpenseTrackerShared

/// All SwiftData access goes through this actor (its own context, off the main thread).
/// It only ever exchanges Sendable value types with the rest of the app.
@ModelActor
actor LocalStore {
    private static let checkpointKey = "ExpenseTracker.expenses.syncCheckpoint"

    // MARK: Categories

    func categories() throws -> [ExpenseCategory] {
        var records = try modelContext.fetch(FetchDescriptor<CategoryRecord>())
        if records.isEmpty {
            // First launch without network: use the same predefined set the server seeds.
            for dto in DefaultCategories.all { modelContext.insert(CategoryRecord(ExpenseCategory(dto: dto))) }
            try modelContext.save()
            records = try modelContext.fetch(FetchDescriptor<CategoryRecord>())
        }
        return records.map { $0.toDomain() }.sorted {
            ($0.isDefault ? 0 : 1, $0.name) < ($1.isDefault ? 0 : 1, $1.name)
        }
    }

    /// Merges the server's list. Categories created offline that are not uploaded yet are kept.
    func replaceCategories(_ categories: [ExpenseCategory]) throws {
        let existing = try modelContext.fetch(FetchDescriptor<CategoryRecord>())
        let byID = Dictionary(uniqueKeysWithValues: existing.map { ($0.id, $0) })
        let incoming = Set(categories.map(\.id))
        for record in existing where !incoming.contains(record.id) && record.syncStatus == .synced {
            modelContext.delete(record)
        }
        for category in categories {
            if let record = byID[category.id] { record.apply(category) } else { modelContext.insert(CategoryRecord(category)) }
        }
        try modelContext.save()
    }

    func saveCategoryLocally(_ category: ExpenseCategory) throws {
        var pending = category
        pending.syncStatus = .pendingUpsert
        if let record = try categoryRecord(id: category.id) {
            record.apply(pending)
        } else {
            modelContext.insert(CategoryRecord(pending))
        }
        try modelContext.save()
    }

    func pendingCategories() throws -> [ExpenseCategory] {
        try modelContext.fetch(FetchDescriptor<CategoryRecord>())
            .filter { $0.syncStatus == .pendingUpsert }
            .map { $0.toDomain() }
    }

    func pendingCategoryIDs() throws -> Set<UUID> {
        Set(try pendingCategories().map(\.id))
    }

    func markCategorySynced(id: UUID) throws {
        guard let record = try categoryRecord(id: id) else { return }
        record.syncStatusRaw = SyncStatus.synced.rawValue
        try modelContext.save()
    }

    func removeCategory(id: UUID) throws {
        if let record = try categoryRecord(id: id) {
            modelContext.delete(record)
            try modelContext.save()
        }
    }

    /// Moves local expenses (synced or still pending) from one category to another.
    func reassignExpenses(from old: UUID, to new: UUID) throws {
        let affected = try modelContext.fetch(FetchDescriptor<ExpenseRecord>(predicate: #Predicate { $0.categoryID == old }))
        for record in affected { record.categoryID = new }
        try modelContext.save()
    }

    // MARK: Expenses

    /// Everything except rows the user already deleted locally.
    func visibleExpenses() throws -> [Expense] {
        try modelContext.fetch(FetchDescriptor<ExpenseRecord>())
            .filter { $0.syncStatus != .pendingDelete }
            .map { $0.toDomain() }
    }

    /// Changes waiting for upload. Rows the server rejected (`.failed`) are not retried automatically.
    func pendingExpenses() throws -> [Expense] {
        try modelContext.fetch(FetchDescriptor<ExpenseRecord>())
            .filter { $0.syncStatus == .pendingUpsert || $0.syncStatus == .pendingDelete }
            .map { $0.toDomain() }
    }

    /// Local create/edit: stamps `updatedAt` and queues the change for upload.
    func saveLocally(_ expense: Expense) throws {
        var pending = expense
        pending.updatedAt = Date()
        pending.syncStatus = .pendingUpsert
        pending.syncError = nil
        if let record = try record(id: expense.id) {
            record.apply(pending)
        } else {
            modelContext.insert(ExpenseRecord(expense: pending))
        }
        try modelContext.save()
    }

    func markPendingDelete(id: UUID) throws {
        guard let record = try record(id: id) else { return }
        record.syncStatusRaw = SyncStatus.pendingDelete.rawValue
        record.syncError = nil
        record.updatedAt = Date() // so last-write-wins can compare it with remote changes
        try modelContext.save()
    }

    /// Marks as synced only if the row was not edited again while the upload was in flight.
    func markSynced(id: UUID, pushedVersion: Date, serverUpdatedAt: Date) throws {
        guard let record = try record(id: id), record.updatedAt == pushedVersion else { return }
        record.syncStatusRaw = SyncStatus.synced.rawValue
        record.syncError = nil
        record.updatedAt = serverUpdatedAt
        try modelContext.save()
    }

    func markFailed(id: UUID, message: String) throws {
        guard let record = try record(id: id) else { return }
        record.syncStatusRaw = SyncStatus.failed.rawValue
        record.syncError = message
        try modelContext.save()
    }

    func removeRecord(id: UUID) throws {
        if let record = try record(id: id) {
            modelContext.delete(record)
            try modelContext.save()
        }
    }

    /// Merges remote changes (including tombstones). Last-write-wins on `updatedAt`:
    /// a newer unsynced local edit is kept and uploaded on the next sync.
    func apply(remote dtos: [ExpenseDTO]) throws {
        guard !dtos.isEmpty else { return }
        let existing = Dictionary(uniqueKeysWithValues:
            try modelContext.fetch(FetchDescriptor<ExpenseRecord>()).map { ($0.id, $0) })

        for dto in dtos {
            let record = existing[dto.id]
            if let record, record.syncStatus != .synced, record.updatedAt > dto.updatedAt { continue }
            if dto.deletedAt != nil {
                if let record { modelContext.delete(record) }
                continue
            }
            let incoming = Expense(dto: dto)
            if let record { record.apply(incoming) } else { modelContext.insert(ExpenseRecord(expense: incoming)) }
        }
        try modelContext.save()

        if let newest = dtos.map(\.updatedAt).max() {
            let current = checkpoint()
            setCheckpoint(max(current ?? .distantPast, newest))
        }
    }

    // MARK: Sync checkpoint (newest server `updatedAt` seen)

    func checkpoint() -> Date? {
        UserDefaults.standard.object(forKey: Self.checkpointKey) as? Date
    }

    private func setCheckpoint(_ date: Date) {
        UserDefaults.standard.set(date, forKey: Self.checkpointKey)
    }

    // MARK: Helpers

    private func record(id: UUID) throws -> ExpenseRecord? {
        var descriptor = FetchDescriptor<ExpenseRecord>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return try modelContext.fetch(descriptor).first
    }

    private func categoryRecord(id: UUID) throws -> CategoryRecord? {
        var descriptor = FetchDescriptor<CategoryRecord>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return try modelContext.fetch(descriptor).first
    }
}

extension LocalStore: LocalDataCleaner {
    func wipe() {
        do {
            try modelContext.delete(model: ExpenseRecord.self)
            try modelContext.delete(model: CategoryRecord.self)
            try modelContext.save()
        } catch {
            assertionFailure("Failed to wipe local data: \(error)")
        }
        UserDefaults.standard.removeObject(forKey: Self.checkpointKey)
    }
}

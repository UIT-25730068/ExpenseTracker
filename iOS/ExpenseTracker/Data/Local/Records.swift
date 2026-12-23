import Foundation
import SwiftData
import ExpenseTrackerShared

@Model
final class ExpenseRecord {
    @Attribute(.unique) var id: UUID
    var title: String
    var amount: Int64
    var date: Date
    var categoryID: UUID
    var locationName: String?
    var locationAddress: String?
    var latitude: Double?
    var longitude: Double?
    var notes: String?
    var updatedAt: Date
    var syncStatusRaw: String
    var syncError: String?

    init(expense: Expense) {
        self.id = expense.id
        self.title = expense.title
        self.amount = expense.amount
        self.date = expense.date
        self.categoryID = expense.categoryID
        self.updatedAt = expense.updatedAt
        self.syncStatusRaw = expense.syncStatus.rawValue
        apply(expense)
    }

    func apply(_ expense: Expense) {
        title = expense.title
        amount = expense.amount
        date = expense.date
        categoryID = expense.categoryID
        locationName = expense.location?.name
        locationAddress = expense.location?.address
        latitude = expense.location?.latitude
        longitude = expense.location?.longitude
        notes = expense.notes
        updatedAt = expense.updatedAt
        syncStatusRaw = expense.syncStatus.rawValue
        syncError = expense.syncError
    }

    var syncStatus: SyncStatus { SyncStatus(rawValue: syncStatusRaw) ?? .synced }

    func toDomain() -> Expense {
        var location: ExpenseLocation?
        if let locationName, let latitude, let longitude {
            location = ExpenseLocation(name: locationName, latitude: latitude, longitude: longitude, address: locationAddress)
        }
        return Expense(id: id, title: title, amount: amount, date: date, categoryID: categoryID,
                       location: location, notes: notes, updatedAt: updatedAt, syncStatus: syncStatus,
                       syncError: syncError)
    }
}

extension Expense {
    /// A remote row that is already in sync.
    init(dto: ExpenseDTO) {
        self.init(id: dto.id, title: dto.title, amount: dto.amount, date: dto.date, categoryID: dto.categoryID,
                  location: dto.location.map(ExpenseLocation.init(dto:)), notes: dto.notes,
                  updatedAt: dto.updatedAt, syncStatus: .synced)
    }
}

@Model
final class CategoryRecord {
    @Attribute(.unique) var id: UUID
    var name: String
    var icon: String
    var colorHex: String
    var isDefault: Bool
    /// Default value lets SwiftData migrate stores created by the Day 1 build.
    var syncStatusRaw: String = SyncStatus.synced.rawValue

    init(_ category: ExpenseCategory) {
        self.id = category.id
        self.name = category.name
        self.icon = category.icon
        self.colorHex = category.colorHex
        self.isDefault = category.isDefault
        self.syncStatusRaw = category.syncStatus.rawValue
    }

    func apply(_ category: ExpenseCategory) {
        name = category.name
        icon = category.icon
        colorHex = category.colorHex
        isDefault = category.isDefault
        syncStatusRaw = category.syncStatus.rawValue
    }

    var syncStatus: SyncStatus { SyncStatus(rawValue: syncStatusRaw) ?? .synced }

    func toDomain() -> ExpenseCategory {
        ExpenseCategory(id: id, name: name, icon: icon, colorHex: colorHex, isDefault: isDefault, syncStatus: syncStatus)
    }
}

import Foundation

public struct LocationDTO: Codable, Sendable, Equatable, Hashable {
    public var name: String
    public var latitude: Double
    public var longitude: Double
    public var address: String?
    public init(name: String, latitude: Double, longitude: Double, address: String? = nil) {
        self.name = name
        self.latitude = latitude
        self.longitude = longitude
        self.address = address
    }
}

public struct ExpenseDTO: Codable, Sendable, Equatable, Identifiable {
    public var id: UUID
    public var title: String
    /// Whole VND (the currency has no minor unit), so `Int64` — never floating point.
    public var amount: Int64
    public var date: Date
    public var categoryID: UUID
    public var location: LocationDTO?
    public var notes: String?
    public var createdAt: Date
    public var updatedAt: Date
    /// Non-nil = tombstone (only returned when `includeDeleted` is requested, for sync).
    public var deletedAt: Date?

    public init(id: UUID, title: String, amount: Int64, date: Date, categoryID: UUID,
                location: LocationDTO?, notes: String?, createdAt: Date, updatedAt: Date, deletedAt: Date?) {
        self.id = id
        self.title = title
        self.amount = amount
        self.date = date
        self.categoryID = categoryID
        self.location = location
        self.notes = notes
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.deletedAt = deletedAt
    }
}

/// Body for creating/updating an expense. `id` is client-generated so offline creation never collides.
public struct UpsertExpenseRequest: Codable, Sendable, Equatable {
    public var id: UUID
    public var title: String
    public var amount: Int64
    public var date: Date
    public var categoryID: UUID
    public var location: LocationDTO?
    public var notes: String?
    public init(id: UUID, title: String, amount: Int64, date: Date, categoryID: UUID,
                location: LocationDTO? = nil, notes: String? = nil) {
        self.id = id
        self.title = title
        self.amount = amount
        self.date = date
        self.categoryID = categoryID
        self.location = location
        self.notes = notes
    }
}

public enum ExpenseSort: String, Codable, CaseIterable, Sendable {
    case dateDesc = "date_desc"
    case dateAsc = "date_asc"
    case amountDesc = "amount_desc"
    case amountAsc = "amount_asc"
    case titleAsc = "title_asc"
}

/// Query for `GET /expenses`. Shared so the app builds exactly what the server parses.
public struct ExpenseListQuery: Sendable, Equatable {
    public var from: Date?
    public var to: Date?
    public var categoryIDs: [UUID]
    public var minAmount: Int64?
    public var maxAmount: Int64?
    public var search: String?
    public var sort: ExpenseSort
    /// Delta sync: only rows whose `updatedAt` is strictly greater.
    public var updatedSince: Date?
    public var includeDeleted: Bool

    public init(from: Date? = nil, to: Date? = nil, categoryIDs: [UUID] = [],
                minAmount: Int64? = nil, maxAmount: Int64? = nil, search: String? = nil,
                sort: ExpenseSort = .dateDesc, updatedSince: Date? = nil, includeDeleted: Bool = false) {
        self.from = from
        self.to = to
        self.categoryIDs = categoryIDs
        self.minAmount = minAmount
        self.maxAmount = maxAmount
        self.search = search
        self.sort = sort
        self.updatedSince = updatedSince
        self.includeDeleted = includeDeleted
    }

    public struct ParseError: Error, Sendable, CustomStringConvertible {
        public let parameter: String
        public var description: String { "Invalid value for query parameter '\(parameter)'." }
    }

    public var queryItems: [URLQueryItem] {
        var items: [URLQueryItem] = [URLQueryItem(name: "sort", value: sort.rawValue)]
        if let from { items.append(.init(name: "from", value: APICoding.string(from: from))) }
        if let to { items.append(.init(name: "to", value: APICoding.string(from: to))) }
        if !categoryIDs.isEmpty {
            items.append(.init(name: "categoryIds", value: categoryIDs.map(\.uuidString).joined(separator: ",")))
        }
        if let minAmount { items.append(.init(name: "minAmount", value: String(minAmount))) }
        if let maxAmount { items.append(.init(name: "maxAmount", value: String(maxAmount))) }
        if let search, !search.isEmpty { items.append(.init(name: "q", value: search)) }
        if let updatedSince { items.append(.init(name: "updatedSince", value: APICoding.string(from: updatedSince))) }
        if includeDeleted { items.append(.init(name: "includeDeleted", value: "true")) }
        return items
    }

    public init(queryItems: [URLQueryItem]) throws {
        self.init()
        func value(_ name: String) -> String? {
            queryItems.first(where: { $0.name == name })?.value.flatMap { $0.isEmpty ? nil : $0 }
        }
        func date(_ name: String) throws -> Date? {
            guard let raw = value(name) else { return nil }
            guard let parsed = APICoding.date(from: raw) else { throw ParseError(parameter: name) }
            return parsed
        }
        func int(_ name: String) throws -> Int64? {
            guard let raw = value(name) else { return nil }
            guard let parsed = Int64(raw) else { throw ParseError(parameter: name) }
            return parsed
        }
        from = try date("from")
        to = try date("to")
        updatedSince = try date("updatedSince")
        minAmount = try int("minAmount")
        maxAmount = try int("maxAmount")
        search = value("q")
        includeDeleted = value("includeDeleted") == "true"
        if let raw = value("sort") {
            guard let parsed = ExpenseSort(rawValue: raw) else { throw ParseError(parameter: "sort") }
            sort = parsed
        }
        if let raw = value("categoryIds") {
            let ids = raw.split(separator: ",").map { UUID(uuidString: String($0)) }
            guard !ids.contains(where: { $0 == nil }) else { throw ParseError(parameter: "categoryIds") }
            categoryIDs = ids.compactMap { $0 }
        }
    }
}

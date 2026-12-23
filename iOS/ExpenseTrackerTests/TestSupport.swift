import Foundation
import ExpenseTrackerShared
@testable import ExpenseTracker

// MARK: - Stubs and mocks shared by the test files

/// Records every request and answers through `handler` (throw `APIError`s to simulate failures).
final class StubAPIClient: APIClient, @unchecked Sendable {
    struct Call: Equatable {
        let method: HTTPMethod
        let path: String
    }

    private(set) var calls: [Call] = []
    var handler: (Endpoint) throws -> Data = { _ in Data("[]".utf8) }

    func send<T: Decodable & Sendable>(_ endpoint: Endpoint, as type: T.Type) async throws -> T {
        calls.append(Call(method: endpoint.method, path: endpoint.path))
        return try APICoding.makeDecoder().decode(T.self, from: try handler(endpoint))
    }

    func send(_ endpoint: Endpoint) async throws {
        calls.append(Call(method: endpoint.method, path: endpoint.path))
        _ = try handler(endpoint)
    }

    func count(_ method: HTTPMethod, _ path: String) -> Int {
        calls.filter { $0.method == method && $0.path == path }.count
    }

    static func encode<T: Encodable>(_ value: T) -> Data {
        (try? APICoding.makeEncoder().encode(value)) ?? Data()
    }
}

final class ExpenseRepositoryMock: ExpenseRepository, @unchecked Sendable {
    var stored: [Expense] = []
    var syncCalls = 0
    var syncError: Error?
    var syncDelayNanoseconds: UInt64 = 0

    func expenses(matching filter: ExpenseFilter) async throws -> [Expense] { filter.apply(to: stored) }

    func save(_ expense: Expense) async throws {
        stored.removeAll { $0.id == expense.id }
        stored.append(expense)
    }

    func delete(id: UUID) async throws { stored.removeAll { $0.id == id } }

    func sync() async throws {
        syncCalls += 1
        if syncDelayNanoseconds > 0 { try await Task.sleep(nanoseconds: syncDelayNanoseconds) }
        if let syncError { throw syncError }
    }
}

final class CategoryRepositoryMock: CategoryRepository, @unchecked Sendable {
    var stored: [ExpenseCategory] = DefaultCategories.all.map(ExpenseCategory.init(dto:))
    var syncCalls = 0
    var syncError: Error?

    func categories() async throws -> [ExpenseCategory] { stored }
    func create(_ category: ExpenseCategory) async throws { stored.append(category) }
    func delete(id: UUID, reassignTo: UUID?) async throws { stored.removeAll { $0.id == id } }

    func sync() async throws {
        syncCalls += 1
        if let syncError { throw syncError }
    }
}

final class SyncServiceMock: SyncService, @unchecked Sendable {
    private(set) var requestCount = 0

    func updates() async -> AsyncStream<SyncState> {
        AsyncStream { $0.yield(.idle(lastSync: nil)) }
    }

    func requestSync() async { requestCount += 1 }
    func start() async {}
    func stop() async {}
}

final class FakeConnectivityMonitor: ConnectivityMonitor, @unchecked Sendable {
    private var continuation: AsyncStream<Bool>.Continuation?

    func updates() -> AsyncStream<Bool> {
        AsyncStream { self.continuation = $0 }
    }

    func send(_ online: Bool) { continuation?.yield(online) }
}

// MARK: - Helpers

let foodCategoryID = DefaultCategories.all[0].id
let othersCategoryID = DefaultCategories.others.id

func makeExpense(id: UUID = UUID(), title: String = "Phở", amount: Int64 = 50_000, daysAgo: Int = 0,
                 category: UUID = foodCategoryID, status: SyncStatus = .pendingUpsert) -> Expense {
    Expense(id: id, title: title, amount: amount,
            date: Date().addingTimeInterval(TimeInterval(-daysAgo * 86_400)),
            categoryID: category, location: nil, notes: nil, updatedAt: Date(), syncStatus: status)
}

func makeDTO(id: UUID = UUID(), title: String = "Remote", amount: Int64 = 10_000, category: UUID = foodCategoryID,
             updatedAt: Date = Date(), deletedAt: Date? = nil) -> ExpenseDTO {
    ExpenseDTO(id: id, title: title, amount: amount, date: Date(), categoryID: category, location: nil, notes: nil,
               createdAt: updatedAt, updatedAt: updatedAt, deletedAt: deletedAt)
}

/// Polls until `condition` holds or the timeout expires.
func waitUntil(timeout: TimeInterval = 2, _ condition: () async -> Bool) async -> Bool {
    let deadline = Date().addingTimeInterval(timeout)
    while Date() < deadline {
        if await condition() { return true }
        try? await Task.sleep(nanoseconds: 10_000_000)
    }
    return await condition()
}

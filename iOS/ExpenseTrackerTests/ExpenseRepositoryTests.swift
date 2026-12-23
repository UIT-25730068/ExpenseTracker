import XCTest
import SwiftData
import ExpenseTrackerShared
@testable import ExpenseTracker

/// Offline-first behaviour against a real (in-memory) SwiftData store and a stubbed server.
final class ExpenseRepositoryTests: XCTestCase {
    private var store: LocalStore!
    private var api: StubAPIClient!
    private var repository: ExpenseRepositoryImpl!

    override func setUp() async throws {
        let container = try ModelContainer(for: ExpenseRecord.self, CategoryRecord.self,
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        store = LocalStore(modelContainer: container)
        await store.wipe() // also resets the sync checkpoint kept in UserDefaults
        api = StubAPIClient()
        repository = ExpenseRepositoryImpl(api: api, store: store)
    }

    /// A server that accepts every upload and echoes it back.
    private func echoingServer(updatedAt: Date) -> (Endpoint) throws -> Data {
        return { endpoint in
            guard endpoint.method == .post else { return Data("[]".utf8) }
            let request = try APICoding.makeDecoder().decode(UpsertExpenseRequest.self, from: endpoint.body ?? Data())
            return StubAPIClient.encode(ExpenseDTO(id: request.id, title: request.title, amount: request.amount,
                                                   date: request.date, categoryID: request.categoryID,
                                                   location: request.location, notes: request.notes,
                                                   createdAt: updatedAt, updatedAt: updatedAt, deletedAt: nil))
        }
    }

    private func all() async throws -> [Expense] {
        try await repository.expenses(matching: ExpenseFilter())
    }

    func testSavedExpenseIsQueuedThenUploaded() async throws {
        try await repository.save(makeExpense(title: "Phở"))
        var rows = try await all()
        XCTAssertEqual(rows.first?.syncStatus, .pendingUpsert)
        XCTAssertEqual(api.count(.post, "expenses"), 0, "saving must not touch the network")

        let serverTime = Date().addingTimeInterval(5)
        api.handler = echoingServer(updatedAt: serverTime)
        try await repository.sync()

        XCTAssertEqual(api.count(.post, "expenses"), 1)
        rows = try await all()
        XCTAssertEqual(rows.first?.syncStatus, .synced)
        XCTAssertEqual(rows.first?.updatedAt.timeIntervalSince1970 ?? 0, serverTime.timeIntervalSince1970, accuracy: 0.001)
    }

    func testRejectedChangeBecomesFailedAndIsNotRetried() async throws {
        try await repository.save(makeExpense())
        api.handler = { endpoint in
            if endpoint.method == .post { throw APIError.http(status: 400, message: "Category does not exist.") }
            return Data("[]".utf8)
        }

        try await repository.sync()
        let rows = try await all()
        XCTAssertEqual(rows.first?.syncStatus, .failed)
        XCTAssertEqual(rows.first?.syncError, "Category does not exist.")

        try await repository.sync()
        XCTAssertEqual(api.count(.post, "expenses"), 1, "failed rows wait for the user instead of being retried")
    }

    func testEditingAFailedExpenseQueuesItAgain() async throws {
        let expense = makeExpense()
        try await repository.save(expense)
        api.handler = { endpoint in
            if endpoint.method == .post { throw APIError.http(status: 422, message: "nope") }
            return Data("[]".utf8)
        }
        try await repository.sync()

        var fixed = expense
        fixed.title = "Fixed"
        try await repository.save(fixed)
        let rows = try await all()
        XCTAssertEqual(rows.first?.syncStatus, .pendingUpsert)
        XCTAssertNil(rows.first?.syncError)
    }

    func testOfflineKeepsTheQueueAndReportsOffline() async throws {
        try await repository.save(makeExpense())
        api.handler = { _ in throw APIError.transport(URLError(.notConnectedToInternet)) }

        do {
            try await repository.sync()
            XCTFail("expected an offline error")
        } catch {
            XCTAssertEqual(error as? DomainError, .offline)
        }
        let rows = try await all()
        XCTAssertEqual(rows.first?.syncStatus, .pendingUpsert)
    }

    func testServerErrorKeepsTheChangeQueuedForRetry() async throws {
        try await repository.save(makeExpense())
        api.handler = { endpoint in
            if endpoint.method == .post { throw APIError.http(status: 503, message: nil) }
            return Data("[]".utf8)
        }

        do {
            try await repository.sync()
            XCTFail("expected a server error")
        } catch {
            guard case DomainError.server = error else { return XCTFail("unexpected error: \(error)") }
        }
        let rows = try await all()
        XCTAssertEqual(rows.first?.syncStatus, .pendingUpsert)
    }

    func testLocalDeleteHidesTheRowAndTreats404AsDone() async throws {
        let id = UUID()
        try await store.apply(remote: [makeDTO(id: id)])
        try await repository.delete(id: id)
        var rows = try await all()
        XCTAssertTrue(rows.isEmpty, "deleted rows disappear immediately, even before the server hears about it")

        api.handler = { endpoint in
            if endpoint.method == .delete { throw APIError.http(status: 404, message: nil) }
            return Data("[]".utf8)
        }
        try await repository.sync()
        XCTAssertEqual(api.count(.delete, "expenses/\(id.uuidString)"), 1)
        let pending = try await store.pendingExpenses()
        XCTAssertTrue(pending.isEmpty)
        rows = try await all()
        XCTAssertTrue(rows.isEmpty)
    }

    func testRemoteTombstoneRemovesTheLocalRow() async throws {
        let id = UUID()
        try await store.apply(remote: [makeDTO(id: id, updatedAt: Date())])
        try await store.apply(remote: [makeDTO(id: id, updatedAt: Date().addingTimeInterval(10),
                                               deletedAt: Date().addingTimeInterval(10))])
        let rows = try await all()
        XCTAssertTrue(rows.isEmpty)
    }

    func testLastWriteWinsBetweenLocalEditAndRemoteChange() async throws {
        let id = UUID()
        try await repository.save(makeExpense(id: id, title: "Local edit"))

        // An older remote version must not overwrite the newer, unsynced local edit.
        try await store.apply(remote: [makeDTO(id: id, title: "Old remote", updatedAt: Date().addingTimeInterval(-3_600))])
        var rows = try await all()
        XCTAssertEqual(rows.first?.title, "Local edit")
        XCTAssertEqual(rows.first?.syncStatus, .pendingUpsert)

        // A newer remote version wins.
        try await store.apply(remote: [makeDTO(id: id, title: "New remote", updatedAt: Date().addingTimeInterval(3_600))])
        rows = try await all()
        XCTAssertEqual(rows.first?.title, "New remote")
        XCTAssertEqual(rows.first?.syncStatus, .synced)
    }

    func testExpenseWaitsForItsCategoryToReachTheServer() async throws {
        let customID = UUID()
        try await store.saveCategoryLocally(ExpenseCategory(id: customID, name: "Pets", icon: "pawprint.fill",
                                                            colorHex: "#FF3B30", isDefault: false))
        try await repository.save(makeExpense(category: customID))

        try await repository.sync()
        XCTAssertEqual(api.count(.post, "expenses"), 0, "uploading now would be rejected: the category is unknown remotely")
        let rows = try await all()
        XCTAssertEqual(rows.first?.syncStatus, .pendingUpsert)
    }
}

final class CategoryRepositoryTests: XCTestCase {
    private var store: LocalStore!
    private var api: StubAPIClient!
    private var repository: CategoryRepositoryImpl!

    override func setUp() async throws {
        let container = try ModelContainer(for: ExpenseRecord.self, CategoryRecord.self,
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        store = LocalStore(modelContainer: container)
        await store.wipe()
        api = StubAPIClient()
        repository = CategoryRepositoryImpl(api: api, store: store)
    }

    private func custom(_ name: String = "Pets") -> ExpenseCategory {
        ExpenseCategory(id: UUID(), name: name, icon: "pawprint.fill", colorHex: "#FF3B30", isDefault: false)
    }

    private func dto(_ category: ExpenseCategory) -> CategoryDTO {
        CategoryDTO(id: category.id, name: category.name, icon: category.icon, colorHex: category.colorHex, isDefault: false)
    }

    func testCategoryCreatedOfflineIsUploadedLater() async throws {
        let pets = custom()
        _ = try await repository.categories() // seeds the predefined ones
        try await repository.create(pets)
        var stored = try await repository.categories()
        XCTAssertEqual(stored.first { $0.id == pets.id }?.syncStatus, .pendingUpsert)

        let serverList = DefaultCategories.all + [dto(pets)]
        api.handler = { endpoint in
            endpoint.method == .post ? StubAPIClient.encode(CategoryDTO(id: pets.id, name: pets.name, icon: pets.icon,
                                                                         colorHex: pets.colorHex, isDefault: false))
                                     : StubAPIClient.encode(serverList)
        }
        try await repository.sync()

        XCTAssertEqual(api.count(.post, "categories"), 1)
        stored = try await repository.categories()
        XCTAssertEqual(stored.first { $0.id == pets.id }?.syncStatus, .synced)
    }

    func testPullKeepsCategoriesThatAreNotUploadedYet() async throws {
        let pets = custom()
        _ = try await repository.categories()
        try await store.saveCategoryLocally(pets)
        // The server does not know it yet.
        try await store.replaceCategories(DefaultCategories.all.map(ExpenseCategory.init(dto:)))
        let stored = try await repository.categories()
        XCTAssertTrue(stored.contains { $0.id == pets.id })
    }

    func testRejectedCategoryIsDroppedAndItsExpensesMoveToOthers() async throws {
        let pets = custom()
        _ = try await repository.categories()
        try await repository.create(pets)
        try await store.saveLocally(makeExpense(category: pets.id))

        api.handler = { endpoint in
            if endpoint.method == .post { throw APIError.http(status: 409, message: "A category named \"Pets\" already exists.") }
            return StubAPIClient.encode(DefaultCategories.all)
        }
        do {
            try await repository.sync()
            XCTFail("expected a conflict")
        } catch {
            guard case DomainError.conflict = error else { return XCTFail("unexpected error: \(error)") }
        }

        let stored = try await repository.categories()
        XCTAssertFalse(stored.contains { $0.id == pets.id })
        let expenses = try await store.visibleExpenses()
        XCTAssertEqual(expenses.first?.categoryID, othersCategoryID)
    }

    func testDeletingACategoryMovesLocalExpenses() async throws {
        let pets = custom()
        _ = try await repository.categories()
        try await store.replaceCategories((DefaultCategories.all + [dto(pets)]).map(ExpenseCategory.init(dto:)))
        try await store.apply(remote: [makeDTO(category: pets.id)])

        try await repository.delete(id: pets.id, reassignTo: othersCategoryID)

        XCTAssertEqual(api.count(.delete, "categories/\(pets.id.uuidString)"), 1)
        let stored = try await repository.categories()
        XCTAssertFalse(stored.contains { $0.id == pets.id })
        let expenses = try await store.visibleExpenses()
        XCTAssertEqual(expenses.first?.categoryID, othersCategoryID)
    }
}

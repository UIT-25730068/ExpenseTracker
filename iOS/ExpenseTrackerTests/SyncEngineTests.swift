import XCTest
@testable import ExpenseTracker

final class SyncEngineTests: XCTestCase {
    private var categories: CategoryRepositoryMock!
    private var expenses: ExpenseRepositoryMock!
    private var monitor: FakeConnectivityMonitor!
    private var engine: SyncEngine!

    override func setUp() async throws {
        categories = CategoryRepositoryMock()
        expenses = ExpenseRepositoryMock()
        monitor = FakeConnectivityMonitor()
        engine = SyncEngine(categories: categories, expenses: expenses, monitor: monitor)
    }

    override func tearDown() async throws {
        await engine.stop() // cancels any pending retry timers
    }

    func testRequestSyncRunsBothRepositories() async {
        await engine.requestSync()

        XCTAssertEqual(categories.syncCalls, 1)
        XCTAssertEqual(expenses.syncCalls, 1)
        guard case .idle(let lastSync) = await engine.currentState() else { return XCTFail("expected idle") }
        XCTAssertNotNil(lastSync)
    }

    func testOfflineFailureIsReportedAsOffline() async {
        expenses.syncError = DomainError.offline
        await engine.requestSync()
        let state = await engine.currentState()
        XCTAssertEqual(state, .offline)
    }

    func testServerFailureIsReportedAsFailedWithMessage() async {
        expenses.syncError = DomainError.server("boom")
        await engine.requestSync()
        let state = await engine.currentState()
        XCTAssertEqual(state, .failed("boom"))
    }

    func testCategoryFailureDoesNotSkipExpenseSync() async {
        categories.syncError = DomainError.server("categories down")
        await engine.requestSync()
        XCTAssertEqual(expenses.syncCalls, 1)
        let state = await engine.currentState()
        XCTAssertEqual(state, .failed("categories down"))
    }

    func testExpiredSessionDoesNotScheduleRetries() async {
        expenses.syncError = DomainError.sessionExpired
        await engine.requestSync()
        guard case .idle = await engine.currentState() else { return XCTFail("expected idle") }
    }

    func testConcurrentRequestsAreCoalesced() async {
        expenses.syncDelayNanoseconds = 50_000_000
        async let first: Void = engine.requestSync()
        async let second: Void = engine.requestSync()
        async let third: Void = engine.requestSync()
        _ = await (first, second, third)

        XCTAssertGreaterThanOrEqual(expenses.syncCalls, 1)
        XCTAssertLessThanOrEqual(expenses.syncCalls, 2, "three callers must not cause three runs")
    }

    func testRegainingConnectivityTriggersASync() async {
        await engine.start()

        monitor.send(false)
        let wentOffline = await waitUntil { await self.engine.currentState() == .offline }
        XCTAssertTrue(wentOffline)
        XCTAssertEqual(expenses.syncCalls, 0, "no sync attempts while offline")

        monitor.send(true)
        let synced = await waitUntil { self.expenses.syncCalls >= 1 }
        XCTAssertTrue(synced)
    }

    func testSubscribersReceiveTheCurrentStateFirst() async {
        let stream = await engine.updates()
        var iterator = stream.makeAsyncIterator()
        let first = await iterator.next()
        XCTAssertEqual(first, .idle(lastSync: nil))
    }
}

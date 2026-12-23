import XCTest
@testable import ExpenseTracker

final class ExpenseSectionTests: XCTestCase {
    private var calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    private let now = ISO8601DateFormatter().date(from: "2026-12-23T10:00:00Z")!

    private func expense(_ title: String, amount: Int64, at iso: String) -> Expense {
        Expense(id: UUID(), title: title, amount: amount, date: ISO8601DateFormatter().date(from: iso)!,
                categoryID: foodCategoryID, location: nil, notes: nil, updatedAt: Date(), syncStatus: .synced)
    }

    func testGroupsByDayWithSubtotals() {
        let items = [
            expense("a", amount: 10_000, at: "2026-12-23T09:00:00Z"),
            expense("b", amount: 5_000, at: "2026-12-23T08:00:00Z"),
            expense("c", amount: 7_000, at: "2026-12-22T20:00:00Z"),
            expense("d", amount: 1_000, at: "2026-12-10T12:00:00Z")
        ]
        let sections = ExpenseSection.make(from: items, groupByDay: true, calendar: calendar, now: now)

        XCTAssertEqual(sections.count, 3)
        XCTAssertEqual(sections[0].title, "Today")
        XCTAssertEqual(sections[0].total, 15_000)
        XCTAssertEqual(sections[0].expenses.map(\.title), ["a", "b"])
        XCTAssertEqual(sections[1].title, "Yesterday")
        XCTAssertEqual(sections[2].total, 1_000)
    }

    func testSingleUntitledSectionWhenNotGrouping() {
        let items = [expense("a", amount: 3, at: "2026-12-23T09:00:00Z"), expense("b", amount: 4, at: "2026-12-01T09:00:00Z")]
        let sections = ExpenseSection.make(from: items, groupByDay: false, calendar: calendar, now: now)
        XCTAssertEqual(sections.count, 1)
        XCTAssertNil(sections[0].title)
        XCTAssertEqual(sections[0].total, 7)
    }

    func testNoExpensesNoSections() {
        XCTAssertTrue(ExpenseSection.make(from: [], groupByDay: true).isEmpty)
    }
}

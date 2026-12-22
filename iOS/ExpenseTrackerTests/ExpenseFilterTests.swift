import XCTest
import ExpenseTrackerShared
@testable import ExpenseTracker

final class ExpenseFilterTests: XCTestCase {
    private let food = UUID()
    private let transport = UUID()

    private func make(_ title: String, amount: Int64, category: UUID, daysAgo: Int = 0, notes: String? = nil) -> Expense {
        Expense(id: UUID(), title: title, amount: amount,
                date: Date().addingTimeInterval(TimeInterval(-daysAgo * 86_400)),
                categoryID: category, location: nil, notes: notes, updatedAt: Date(), syncStatus: .synced)
    }

    private lazy var sample: [Expense] = [
        make("Phở bò", amount: 60_000, category: food, daysAgo: 1),
        make("Grab", amount: 45_000, category: transport, daysAgo: 2, notes: "to office"),
        make("Cà phê", amount: 35_000, category: food, daysAgo: 0)
    ]

    func testSortByAmountDescending() {
        let result = ExpenseFilter(sort: .amountDesc).apply(to: sample)
        XCTAssertEqual(result.map(\.amount), [60_000, 45_000, 35_000])
    }

    func testDefaultSortIsNewestFirst() {
        XCTAssertEqual(ExpenseFilter().apply(to: sample).map(\.title), ["Cà phê", "Phở bò", "Grab"])
    }

    func testFilterByCategory() {
        let result = ExpenseFilter(categoryIDs: [food]).apply(to: sample)
        XCTAssertEqual(Set(result.map(\.title)), ["Phở bò", "Cà phê"])
    }

    func testSearchIgnoresCaseAndDiacritics() {
        XCTAssertEqual(ExpenseFilter(searchText: "pho").apply(to: sample).map(\.title), ["Phở bò"])
        XCTAssertEqual(ExpenseFilter(searchText: "OFFICE").apply(to: sample).map(\.title), ["Grab"]) // matches notes
    }

    func testAmountRange() {
        let result = ExpenseFilter(minAmount: 40_000, maxAmount: 50_000).apply(to: sample)
        XCTAssertEqual(result.map(\.title), ["Grab"])
    }

    func testDateRange() {
        let from = Date().addingTimeInterval(-1.5 * 86_400)
        let result = ExpenseFilter(from: from).apply(to: sample)
        XCTAssertEqual(Set(result.map(\.title)), ["Phở bò", "Cà phê"])
    }
}

import XCTest
@testable import ExpenseTrackerShared

final class ValidationTests: XCTestCase {
    func testEmail() {
        XCTAssertTrue(ValidationRules.validateEmail("a.b+c@example.com").isEmpty)
        XCTAssertEqual(ValidationRules.validateEmail("nope"), [.emailInvalid])
        XCTAssertEqual(ValidationRules.validateEmail("a@b"), [.emailInvalid])
    }

    func testPassword() {
        XCTAssertEqual(ValidationRules.validatePassword("short"), [.passwordTooShort(min: 8)])
        XCTAssertTrue(ValidationRules.validatePassword("longenough1").isEmpty)
    }

    func testExpenseRules() {
        let now = Date()
        XCTAssertTrue(ValidationRules.validateExpense(title: "Pho", amount: 50_000, date: now, notes: nil, location: nil).isEmpty)
        XCTAssertEqual(ValidationRules.validateExpense(title: "  ", amount: 0, date: now, notes: nil, location: nil),
                       [.titleEmpty, .amountNotPositive])
        XCTAssertTrue(ValidationRules.validateExpense(title: "x", amount: 1, date: now.addingTimeInterval(86_400 * 400),
                                                      notes: nil, location: nil).contains(.dateOutOfRange))
    }

    func testQueryRoundTrip() throws {
        let id = UUID()
        let query = ExpenseListQuery(from: Date(timeIntervalSince1970: 1_700_000_000.123), categoryIDs: [id],
                                     minAmount: 10, search: "cafe", sort: .amountDesc, includeDeleted: true)
        let parsed = try ExpenseListQuery(queryItems: query.queryItems)
        XCTAssertEqual(parsed.categoryIDs, [id])
        XCTAssertEqual(parsed.sort, .amountDesc)
        XCTAssertEqual(parsed.minAmount, 10)
        XCTAssertEqual(parsed.search, "cafe")
        XCTAssertTrue(parsed.includeDeleted)
        XCTAssertEqual(parsed.from!.timeIntervalSince1970, 1_700_000_000.123, accuracy: 0.001)
    }

    func testQueryRejectsGarbage() {
        XCTAssertThrowsError(try ExpenseListQuery(queryItems: [.init(name: "sort", value: "bogus")]))
    }

    func testDefaultCategoryIDsAreStable() {
        XCTAssertEqual(DefaultCategories.all.count, 7)
        XCTAssertEqual(DefaultCategories.all[0].id.uuidString, "00000000-0000-4000-8000-000000000001")
        XCTAssertEqual(Set(DefaultCategories.all.map(\.id)).count, 7)
    }
}

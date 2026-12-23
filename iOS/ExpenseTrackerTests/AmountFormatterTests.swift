import XCTest
@testable import ExpenseTracker

final class AmountFormatterTests: XCTestCase {
    func testGroupingUsesDots() {
        XCTAssertEqual(AmountFormatter.grouped("1250000"), "1.250.000")
        XCTAssertEqual(AmountFormatter.grouped("999"), "999")
        XCTAssertEqual(AmountFormatter.grouped("1000"), "1.000")
    }

    func testLeadingZerosAreDropped() {
        XCTAssertEqual(AmountFormatter.grouped("0005"), "5")
        XCTAssertEqual(AmountFormatter.grouped("000"), "0")
        XCTAssertEqual(AmountFormatter.grouped(""), "")
    }

    func testParseAcceptsAnySeparatorStyle() {
        XCTAssertEqual(AmountFormatter.parse("1.250.000 ₫"), 1_250_000)
        XCTAssertEqual(AmountFormatter.parse("12,500"), 12_500)
        XCTAssertEqual(AmountFormatter.parse("50000"), 50_000)
    }

    func testParseRejectsEmptyAndOversizedInput() {
        XCTAssertNil(AmountFormatter.parse(""))
        XCTAssertNil(AmountFormatter.parse("abc"))
        XCTAssertNil(AmountFormatter.parse(String(repeating: "9", count: 25)))
    }

    func testReformatWhileTyping() {
        XCTAssertEqual(AmountFormatter.reformat("1250000"), "1.250.000")
        XCTAssertEqual(AmountFormatter.reformat("1.250.0000"), "12.500.000")
        XCTAssertEqual(AmountFormatter.reformat("x1y2"), "12")
    }
}

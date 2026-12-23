import XCTest
@testable import ExpenseTracker

final class DatePresetTests: XCTestCase {
    private var calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    private let now = ISO8601DateFormatter().date(from: "2026-12-23T10:00:00Z")!

    private func iso(_ date: Date) -> String { ISO8601DateFormatter().string(from: date) }

    func testToday() throws {
        let range = try XCTUnwrap(DatePreset.today.range(now: now, calendar: calendar))
        XCTAssertEqual(iso(range.lowerBound), "2026-12-23T00:00:00Z")
        XCTAssertEqual(iso(range.upperBound), "2026-12-23T23:59:59Z")
    }

    func testLast7DaysIncludesToday() throws {
        let range = try XCTUnwrap(DatePreset.last7Days.range(now: now, calendar: calendar))
        XCTAssertEqual(iso(range.lowerBound), "2026-12-17T00:00:00Z")
        XCTAssertEqual(iso(range.upperBound), "2026-12-23T23:59:59Z")
    }

    func testThisAndLastMonth() throws {
        let this = try XCTUnwrap(DatePreset.thisMonth.range(now: now, calendar: calendar))
        XCTAssertEqual(iso(this.lowerBound), "2026-12-01T00:00:00Z")
        XCTAssertEqual(iso(this.upperBound), "2026-12-31T23:59:59Z")

        let last = try XCTUnwrap(DatePreset.lastMonth.range(now: now, calendar: calendar))
        XCTAssertEqual(iso(last.lowerBound), "2026-11-01T00:00:00Z")
        XCTAssertEqual(iso(last.upperBound), "2026-11-30T23:59:59Z")
    }

    func testAllAndCustomHaveNoRange() {
        XCTAssertNil(DatePreset.all.range(now: now, calendar: calendar))
        XCTAssertNil(DatePreset.custom.range(now: now, calendar: calendar))
    }

    func testCustomRangeIsOrderedAndInclusive() throws {
        let early = ISO8601DateFormatter().date(from: "2026-12-01T15:00:00Z")!
        let late = ISO8601DateFormatter().date(from: "2026-12-05T08:00:00Z")!
        // Reversed on purpose: the helper orders them.
        let range = try XCTUnwrap(DatePreset.dayRange(from: late, to: early, calendar: calendar))
        XCTAssertEqual(iso(range.lowerBound), "2026-12-01T00:00:00Z")
        XCTAssertEqual(iso(range.upperBound), "2026-12-05T23:59:59Z")
    }
}

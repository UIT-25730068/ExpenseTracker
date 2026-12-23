import Foundation

enum DatePreset: String, CaseIterable, Identifiable, Sendable {
    case all, today, last7Days, thisMonth, lastMonth, custom

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: return "All time"
        case .today: return "Today"
        case .last7Days: return "Last 7 days"
        case .thisMonth: return "This month"
        case .lastMonth: return "Last month"
        case .custom: return "Custom range"
        }
    }

    /// Inclusive range for the preset; `nil` for `.all` and `.custom`.
    func range(now: Date = Date(), calendar: Calendar = .current) -> ClosedRange<Date>? {
        let startOfToday = calendar.startOfDay(for: now)
        switch self {
        case .all, .custom:
            return nil
        case .today:
            return Self.dayRange(from: startOfToday, to: startOfToday, calendar: calendar)
        case .last7Days:
            guard let start = calendar.date(byAdding: .day, value: -6, to: startOfToday) else { return nil }
            return Self.dayRange(from: start, to: startOfToday, calendar: calendar)
        case .thisMonth:
            return Self.monthRange(containing: now, calendar: calendar)
        case .lastMonth:
            guard let previous = calendar.date(byAdding: .month, value: -1, to: now) else { return nil }
            return Self.monthRange(containing: previous, calendar: calendar)
        }
    }

    /// From the start of `first` to the last second of `last`.
    static func dayRange(from first: Date, to last: Date, calendar: Calendar = .current) -> ClosedRange<Date>? {
        let start = calendar.startOfDay(for: min(first, last))
        let lastDay = calendar.startOfDay(for: max(first, last))
        guard let end = calendar.date(byAdding: DateComponents(day: 1, second: -1), to: lastDay) else { return nil }
        return start...end
    }

    private static func monthRange(containing date: Date, calendar: Calendar) -> ClosedRange<Date>? {
        guard let interval = calendar.dateInterval(of: .month, for: date) else { return nil }
        return interval.start...interval.end.addingTimeInterval(-1)
    }
}

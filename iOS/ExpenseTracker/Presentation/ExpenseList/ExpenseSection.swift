import Foundation

/// A group of rows in the list. When sorting by date the list is grouped per day (with a daily subtotal).
struct ExpenseSection: Identifiable, Equatable {
    let id: String
    let title: String?
    let total: Int64
    let expenses: [Expense]

    /// `expenses` must already be sorted; consecutive items on the same calendar day are grouped.
    static func make(from expenses: [Expense], groupByDay: Bool,
                     calendar: Calendar = .current, now: Date = Date()) -> [ExpenseSection] {
        guard !expenses.isEmpty else { return [] }
        guard groupByDay else {
            return [ExpenseSection(id: "all", title: nil, total: expenses.reduce(0) { $0 + $1.amount }, expenses: expenses)]
        }

        var sections: [ExpenseSection] = []
        var currentDay: Date?
        var bucket: [Expense] = []

        func flush() {
            guard let day = currentDay, !bucket.isEmpty else { return }
            sections.append(ExpenseSection(id: String(day.timeIntervalSince1970),
                                           title: title(for: day, calendar: calendar, now: now),
                                           total: bucket.reduce(0) { $0 + $1.amount },
                                           expenses: bucket))
            bucket = []
        }

        for expense in expenses {
            let day = calendar.startOfDay(for: expense.date)
            if day != currentDay {
                flush()
                currentDay = day
            }
            bucket.append(expense)
        }
        flush()
        return sections
    }

    private static func title(for day: Date, calendar: Calendar, now: Date) -> String {
        if calendar.isDate(day, inSameDayAs: now) { return "Today" }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(day, inSameDayAs: yesterday) {
            return "Yesterday"
        }
        return day.formatted(.dateTime.weekday(.wide).day().month(.wide).year())
    }
}

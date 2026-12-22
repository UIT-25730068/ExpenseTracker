import SwiftUI

struct ExpenseRow: View {
    let expense: Expense
    let category: ExpenseCategory?

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: category?.icon ?? "questionmark.circle")
                .font(.title3)
                .foregroundStyle(.white)
                .frame(width: 40, height: 40)
                .background(Color(hex: category?.colorHex ?? "#8E8E93"), in: Circle())
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(expense.title).font(.body.weight(.medium)).lineLimit(1)
                Text(subtitle).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
            }

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 2) {
                Text(CurrencyFormatter.string(from: expense.amount))
                    .font(.body.weight(.semibold))
                    .monospacedDigit()
                if expense.syncStatus != .synced {
                    Label("Waiting to sync", systemImage: "arrow.triangle.2.circlepath")
                        .labelStyle(.iconOnly)
                        .font(.caption2)
                        .foregroundStyle(.orange)
                }
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }

    private var subtitle: String {
        var parts = [expense.date.formatted(date: .abbreviated, time: .omitted)]
        if let category { parts.append(category.name) }
        if let place = expense.location?.name { parts.append(place) }
        return parts.joined(separator: " · ")
    }
}

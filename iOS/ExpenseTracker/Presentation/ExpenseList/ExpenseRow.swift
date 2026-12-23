import SwiftUI

struct ExpenseRow: View {
    let expense: Expense
    let category: ExpenseCategory?
    @ScaledMetric(relativeTo: .body) private var badgeSize: CGFloat = 40

    var body: some View {
        HStack(spacing: 12) {
            CategoryBadge(category: category, size: badgeSize)

            VStack(alignment: .leading, spacing: 2) {
                Text(expense.title).font(.body.weight(.medium)).lineLimit(1)
                Text(subtitle).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
            }

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 2) {
                Text(CurrencyFormatter.string(from: expense.amount))
                    .font(.body.weight(.semibold))
                    .monospacedDigit()
                statusIcon
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var statusIcon: some View {
        switch expense.syncStatus {
        case .pendingUpsert, .pendingDelete:
            Image(systemName: "arrow.triangle.2.circlepath")
                .font(.caption2)
                .foregroundStyle(.orange)
                .accessibilityLabel("Waiting to sync")
        case .failed:
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.caption2)
                .foregroundStyle(.red)
                .accessibilityLabel("Sync failed")
        case .synced:
            EmptyView()
        }
    }

    private var subtitle: String {
        var parts = [expense.date.formatted(date: .abbreviated, time: .omitted)]
        if let category { parts.append(category.name) }
        if let place = expense.location?.name { parts.append(place) }
        return parts.joined(separator: " · ")
    }
}

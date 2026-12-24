import SwiftUI
import MapKit

/// Detail column of the split view (pushed on iPhone). Side-by-side layout when there is room.
struct ExpenseDetailView: View {
    let expense: Expense
    let category: ExpenseCategory?
    let onEdit: () -> Void
    let onDelete: () -> Void

    var body: some View {
        ScrollView {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 24) {
                    summary.frame(minWidth: 280, maxWidth: .infinity, alignment: .leading)
                    locationCard.frame(minWidth: 280, maxWidth: .infinity)
                }
                VStack(alignment: .leading, spacing: 24) {
                    summary
                    locationCard
                }
            }
            .padding()
        }
        .navigationTitle(expense.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button("Edit", systemImage: "pencil", action: onEdit)
                Button("Delete", systemImage: "trash", role: .destructive, action: onDelete)
            }
        }
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(CurrencyFormatter.string(from: expense.amount))
                .font(.largeTitle.bold())
                .monospacedDigit()

            HStack(spacing: 10) {
                CategoryBadge(category: category, size: 32)
                Text(category?.name ?? "Uncategorized").font(.headline)
            }

            VStack(alignment: .leading, spacing: 12) {
                DetailRow(label: "Date", value: expense.date.formatted(date: .complete, time: .omitted))
                if let notes = expense.notes { DetailRow(label: "Notes", value: notes) }
                syncRow
            }
        }
    }

    @ViewBuilder
    private var syncRow: some View {
        switch expense.syncStatus {
        case .synced:
            EmptyView()
        case .pendingUpsert, .pendingDelete:
            Label("Waiting to sync", systemImage: "arrow.triangle.2.circlepath").foregroundStyle(.orange)
        case .failed:
            VStack(alignment: .leading, spacing: 4) {
                Label("The server rejected this expense", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.red)
                if let message = expense.syncError {
                    Text(message).font(.footnote).foregroundStyle(.secondary)
                }
                Text("Edit it to try again, or delete it.").font(.footnote).foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder
    private var locationCard: some View {
        if let location = expense.location {
            VStack(alignment: .leading, spacing: 8) {
                Map(initialPosition: .region(MKCoordinateRegion(
                    center: location.coordinate,
                    span: MKCoordinateSpan(latitudeDelta: 0.006, longitudeDelta: 0.006)))) {
                    Marker(location.name, coordinate: location.coordinate)
                }
                .frame(height: 240)
                .clipShape(RoundedRectangle(cornerRadius: 12))

                Text(location.name).font(.headline)
                if let address = location.address {
                    Text(address).font(.subheadline).foregroundStyle(.secondary)
                }
                if let url = mapsURL(for: location) {
                    Link("Open in Maps", destination: url)
                }
            }
        }
    }

    private func mapsURL(for location: ExpenseLocation) -> URL? {
        var components = URLComponents(string: "https://maps.apple.com/")
        components?.queryItems = [URLQueryItem(name: "ll", value: "\(location.latitude),\(location.longitude)"),
                                  URLQueryItem(name: "q", value: location.name)]
        return components?.url
    }
}

private struct DetailRow: View {
    let label: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.footnote).foregroundStyle(.secondary)
            Text(value)
        }
    }
}

import SwiftUI

/// Thin status strip: offline / syncing / retrying / rejected changes. Hidden when everything is fine.
struct SyncBanner: View {
    let state: SyncState
    let pendingCount: Int
    let failedCount: Int

    var body: some View {
        if let content {
            Label(content.text, systemImage: content.icon)
                .font(.footnote.weight(.medium))
                .padding(.vertical, 6)
                .padding(.horizontal)
                .frame(maxWidth: .infinity)
                .background(content.color.opacity(0.18))
                .accessibilityElement(children: .combine)
        }
    }

    private var content: (text: String, icon: String, color: Color)? {
        switch state {
        case .offline:
            let text = pendingCount > 0
                ? "Offline — \(changes(pendingCount)) will sync when you're back online"
                : "Offline — showing saved data"
            return (text, "wifi.slash", .orange)
        case .failed(let message):
            return ("Sync problem, retrying soon. \(message)", "exclamationmark.arrow.triangle.2.circlepath", .red)
        case .syncing:
            return pendingCount > 0 ? ("Syncing \(changes(pendingCount))…", "arrow.triangle.2.circlepath", .blue) : nil
        case .idle:
            return failedCount > 0
                ? ("\(changes(failedCount)) rejected by the server. Open them to fix or delete.", "exclamationmark.triangle.fill", .red)
                : nil
        }
    }

    private func changes(_ count: Int) -> String {
        count == 1 ? "1 change" : "\(count) changes"
    }
}

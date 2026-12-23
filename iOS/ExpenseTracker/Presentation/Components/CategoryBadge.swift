import SwiftUI

/// Colored circle with the category's SF Symbol.
struct CategoryBadge: View {
    let icon: String
    let colorHex: String
    var size: CGFloat = 40

    init(category: ExpenseCategory?, size: CGFloat = 40) {
        self.icon = category?.icon ?? "questionmark.circle"
        self.colorHex = category?.colorHex ?? "#8E8E93"
        self.size = size
    }

    init(icon: String, colorHex: String, size: CGFloat = 40) {
        self.icon = icon
        self.colorHex = colorHex
        self.size = size
    }

    var body: some View {
        Image(systemName: icon)
            .font(.system(size: size * 0.45))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(Color(hex: colorHex), in: Circle())
            .accessibilityHidden(true)
    }
}

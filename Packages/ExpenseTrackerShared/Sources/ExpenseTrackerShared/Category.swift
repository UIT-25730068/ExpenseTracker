import Foundation

public struct CategoryDTO: Codable, Sendable, Equatable, Identifiable {
    public var id: UUID
    public var name: String
    /// SF Symbol name.
    public var icon: String
    /// `#RRGGBB`
    public var colorHex: String
    public var isDefault: Bool
    public init(id: UUID, name: String, icon: String, colorHex: String, isDefault: Bool) {
        self.id = id
        self.name = name
        self.icon = icon
        self.colorHex = colorHex
        self.isDefault = isDefault
    }
}

/// Body for creating or updating a custom category. `id` is client-generated (offline-first).
public struct UpsertCategoryRequest: Codable, Sendable, Equatable {
    public var id: UUID?
    public var name: String
    public var icon: String
    public var colorHex: String
    public init(id: UUID? = nil, name: String, icon: String, colorHex: String) {
        self.id = id
        self.name = name
        self.icon = icon
        self.colorHex = colorHex
    }
}

/// Predefined categories. Fixed IDs so the server seed and the client's offline seed agree.
public enum DefaultCategories {
    private static func id(_ n: Int) -> UUID {
        UUID(uuidString: String(format: "00000000-0000-4000-8000-%012d", n))!
    }

    public static let all: [CategoryDTO] = [
        CategoryDTO(id: id(1), name: "Food", icon: "fork.knife", colorHex: "#FF9500", isDefault: true),
        CategoryDTO(id: id(2), name: "Transportation", icon: "car.fill", colorHex: "#007AFF", isDefault: true),
        CategoryDTO(id: id(3), name: "Entertainment", icon: "film.fill", colorHex: "#AF52DE", isDefault: true),
        CategoryDTO(id: id(4), name: "Utilities", icon: "bolt.fill", colorHex: "#FFCC00", isDefault: true),
        CategoryDTO(id: id(5), name: "Shopping", icon: "bag.fill", colorHex: "#FF2D55", isDefault: true),
        CategoryDTO(id: id(6), name: "Health", icon: "heart.fill", colorHex: "#34C759", isDefault: true),
        CategoryDTO(id: id(7), name: "Others", icon: "ellipsis.circle.fill", colorHex: "#8E8E93", isDefault: true)
    ]

    /// Fallback category used when a category is deleted and the user does not pick another.
    public static var others: CategoryDTO { all[all.count - 1] }
}

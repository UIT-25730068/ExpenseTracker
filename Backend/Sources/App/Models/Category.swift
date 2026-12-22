import Fluent
import Vapor

/// `userID == nil` means a predefined category visible to everyone.
final class Category: Model, @unchecked Sendable {
    static let schema = "categories"

    @ID(key: .id) var id: UUID?
    @OptionalField(key: "user_id") var userID: UUID?
    @Field(key: "name") var name: String
    @Field(key: "icon") var icon: String
    @Field(key: "color_hex") var colorHex: String
    @Field(key: "is_default") var isDefault: Bool
    @Timestamp(key: "created_at", on: .create) var createdAt: Date?
    @Timestamp(key: "updated_at", on: .update) var updatedAt: Date?
    /// Soft delete keeps foreign keys from tombstoned expenses valid.
    @OptionalField(key: "deleted_at") var deletedAt: Date?

    init() {}

    init(id: UUID? = nil, userID: UUID?, name: String, icon: String, colorHex: String, isDefault: Bool) {
        self.id = id
        self.userID = userID
        self.name = name
        self.icon = icon
        self.colorHex = colorHex
        self.isDefault = isDefault
    }
}

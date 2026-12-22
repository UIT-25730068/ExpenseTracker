import Fluent
import Vapor

final class Expense: Model, @unchecked Sendable {
    static let schema = "expenses"

    @ID(key: .id) var id: UUID?
    @Field(key: "user_id") var userID: UUID
    @Field(key: "category_id") var categoryID: UUID
    @Field(key: "title") var title: String
    /// Whole VND.
    @Field(key: "amount") var amount: Int64
    @Field(key: "date") var date: Date
    @OptionalField(key: "location_name") var locationName: String?
    @OptionalField(key: "location_address") var locationAddress: String?
    @OptionalField(key: "latitude") var latitude: Double?
    @OptionalField(key: "longitude") var longitude: Double?
    @OptionalField(key: "notes") var notes: String?
    @Timestamp(key: "created_at", on: .create) var createdAt: Date?
    @Timestamp(key: "updated_at", on: .update) var updatedAt: Date?
    /// Tombstone used for delta sync.
    @OptionalField(key: "deleted_at") var deletedAt: Date?

    init() {}
}

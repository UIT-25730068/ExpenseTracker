import Fluent
import ExpenseTrackerShared

struct CreateUser: AsyncMigration {
    func prepare(on database: Database) async throws {
        try await database.schema(User.schema)
            .id()
            .field("email", .string, .required)
            .field("password_hash", .string, .required)
            .field("created_at", .datetime)
            .unique(on: "email")
            .create()
    }

    func revert(on database: Database) async throws {
        try await database.schema(User.schema).delete()
    }
}

struct CreateCategory: AsyncMigration {
    func prepare(on database: Database) async throws {
        try await database.schema(Category.schema)
            .id()
            .field("user_id", .uuid, .references(User.schema, "id", onDelete: .cascade))
            .field("name", .string, .required)
            .field("icon", .string, .required)
            .field("color_hex", .string, .required)
            .field("is_default", .bool, .required)
            .field("created_at", .datetime)
            .field("updated_at", .datetime)
            .field("deleted_at", .datetime)
            .create()
    }

    func revert(on database: Database) async throws {
        try await database.schema(Category.schema).delete()
    }
}

struct CreateExpense: AsyncMigration {
    func prepare(on database: Database) async throws {
        try await database.schema(Expense.schema)
            .id()
            .field("user_id", .uuid, .required, .references(User.schema, "id", onDelete: .cascade))
            .field("category_id", .uuid, .required, .references(Category.schema, "id"))
            .field("title", .string, .required)
            .field("amount", .int64, .required)
            .field("date", .datetime, .required)
            .field("location_name", .string)
            .field("location_address", .string)
            .field("latitude", .double)
            .field("longitude", .double)
            .field("notes", .string)
            .field("created_at", .datetime)
            .field("updated_at", .datetime)
            .field("deleted_at", .datetime)
            .create()
    }

    func revert(on database: Database) async throws {
        try await database.schema(Expense.schema).delete()
    }
}

struct SeedDefaultCategories: AsyncMigration {
    func prepare(on database: Database) async throws {
        for dto in DefaultCategories.all {
            let category = Category(id: dto.id, userID: nil, name: dto.name, icon: dto.icon,
                                    colorHex: dto.colorHex, isDefault: true)
            try await category.save(on: database)
        }
    }

    func revert(on database: Database) async throws {
        try await Category.query(on: database).filter(\.$isDefault == true).delete()
    }
}

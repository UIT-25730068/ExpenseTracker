import Fluent
import Vapor
import ExpenseTrackerShared

struct CategoryController: RouteCollection {
    func boot(routes: RoutesBuilder) throws {
        let categories = routes.grouped("categories")
        categories.get(use: list)
        categories.post(use: create)
        categories.group(":id") { category in
            category.put(use: update)
            category.delete(use: remove)
        }
    }

    /// Predefined categories + the caller's own, excluding deleted ones.
    private func visibleCategories(for userID: UUID, on db: Database) async throws -> [Category] {
        try await Category.query(on: db)
            .filter(\.$deletedAt == nil)
            .group(.or) { group in
                group.filter(\.$userID == nil)
                group.filter(\.$userID == userID)
            }
            .sort(\.$isDefault, .descending)
            .sort(\.$name, .ascending)
            .all()
    }

    @Sendable
    func list(req: Request) async throws -> [CategoryDTO] {
        let userID = try req.requireUserID()
        return try await visibleCategories(for: userID, on: req.db).map { try $0.toDTO() }
    }

    @Sendable
    func create(req: Request) async throws -> Response {
        let userID = try req.requireUserID()
        let body = try req.content.decode(UpsertCategoryRequest.self)
        try body.validationIssues().throwIfAny()
        try await ensureUniqueName(body.name, excluding: body.id, userID: userID, on: req.db)

        // Idempotent for offline retries: same client-generated id + same owner → update.
        if let id = body.id, let existing = try await Category.find(id, on: req.db) {
            guard existing.userID == userID, existing.deletedAt == nil else {
                throw Abort(.conflict, reason: "A category with this id already exists.")
            }
            apply(body, to: existing)
            try await existing.save(on: req.db)
            return try jsonResponse(try existing.toDTO())
        }

        let category = Category(id: body.id, userID: userID, name: "", icon: "", colorHex: "", isDefault: false)
        apply(body, to: category)
        try await category.save(on: req.db)
        return try jsonResponse(try category.toDTO(), status: .created)
    }

    @Sendable
    func update(req: Request) async throws -> CategoryDTO {
        let userID = try req.requireUserID()
        let category = try await ownedCategory(req, userID: userID)
        let body = try req.content.decode(UpsertCategoryRequest.self)
        try body.validationIssues().throwIfAny()
        try await ensureUniqueName(body.name, excluding: try category.requireID(), userID: userID, on: req.db)
        apply(body, to: category)
        try await category.save(on: req.db)
        return try category.toDTO()
    }

    /// `DELETE /categories/:id?reassignTo=<uuid>` — if the category is in use, the caller must say
    /// where its expenses should go, otherwise 409.
    @Sendable
    func remove(req: Request) async throws -> HTTPStatus {
        let userID = try req.requireUserID()
        let category = try await ownedCategory(req, userID: userID)
        let categoryID = try category.requireID()

        let inUse = try await Expense.query(on: req.db)
            .filter(\.$userID == userID)
            .filter(\.$categoryID == categoryID)
            .filter(\.$deletedAt == nil)
            .all()

        if !inUse.isEmpty {
            guard let target = req.query[UUID.self, at: "reassignTo"] else {
                throw Abort(.conflict, reason: "Category is used by \(inUse.count) expense(s). Pass reassignTo=<categoryId>.")
            }
            guard target != categoryID,
                  try await visibleCategories(for: userID, on: req.db).contains(where: { $0.id == target }) else {
                throw Abort(.badRequest, reason: "reassignTo is not a valid category.")
            }
            for expense in inUse {
                expense.categoryID = target
                try await expense.save(on: req.db) // bumps updated_at so clients pick it up on delta sync
            }
        }

        category.deletedAt = Date()
        try await category.save(on: req.db)
        return .noContent
    }

    // MARK: Helpers

    private func apply(_ body: UpsertCategoryRequest, to category: Category) {
        category.name = body.name.trimmingCharacters(in: .whitespacesAndNewlines)
        category.icon = body.icon.trimmingCharacters(in: .whitespacesAndNewlines)
        category.colorHex = body.colorHex.uppercased()
    }

    private func ownedCategory(_ req: Request, userID: UUID) async throws -> Category {
        guard let id = req.parameters.get("id", as: UUID.self),
              let category = try await Category.find(id, on: req.db),
              category.deletedAt == nil else {
            throw Abort(.notFound, reason: "Category not found.")
        }
        if category.isDefault { throw Abort(.forbidden, reason: "Predefined categories cannot be changed.") }
        guard category.userID == userID else { throw Abort(.notFound, reason: "Category not found.") }
        return category
    }

    private func ensureUniqueName(_ name: String, excluding id: UUID?, userID: UUID, on db: Database) async throws {
        let wanted = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let clash = try await visibleCategories(for: userID, on: db).contains {
            $0.id != id && $0.name.lowercased() == wanted
        }
        if clash { throw Abort(.conflict, reason: "A category named \"\(name)\" already exists.") }
    }
}

import Fluent
import Vapor
import ExpenseTrackerShared

struct ExpenseController: RouteCollection {
    func boot(routes: RoutesBuilder) throws {
        let expenses = routes.grouped("expenses")
        expenses.get(use: list)
        expenses.post(use: create)
        expenses.group(":id") { expense in
            expense.put(use: update)
            expense.delete(use: remove)
        }
    }

    /// `GET /expenses` — filter/sort/search + delta sync. Parameters are defined by `ExpenseListQuery`.
    @Sendable
    func list(req: Request) async throws -> [ExpenseDTO] {
        let userID = try req.requireUserID()

        let query: ExpenseListQuery
        do {
            let items = URLComponents(string: req.url.string)?.queryItems ?? []
            query = try ExpenseListQuery(queryItems: items)
        } catch {
            throw Abort(.badRequest, reason: "\(error)")
        }

        let builder = Expense.query(on: req.db).filter(\.$userID == userID)
        if !query.includeDeleted { builder.filter(\.$deletedAt == nil) }
        if let from = query.from { builder.filter(\.$date >= from) }
        if let to = query.to { builder.filter(\.$date <= to) }
        if !query.categoryIDs.isEmpty { builder.filter(\.$categoryID ~~ query.categoryIDs) }
        if let min = query.minAmount { builder.filter(\.$amount >= min) }
        if let max = query.maxAmount { builder.filter(\.$amount <= max) }
        if let since = query.updatedSince { builder.filter(\.$updatedAt > since) }
        if let term = query.search?.trimmingCharacters(in: .whitespacesAndNewlines), !term.isEmpty {
            builder.group(.or) { group in
                group.filter(\.$title, .contains(inverse: false, .anywhere), term)
                group.filter(\.$notes, .contains(inverse: false, .anywhere), term)
                group.filter(\.$locationName, .contains(inverse: false, .anywhere), term)
            }
        }

        switch query.sort {
        case .dateDesc: builder.sort(\.$date, .descending)
        case .dateAsc: builder.sort(\.$date, .ascending)
        case .amountDesc: builder.sort(\.$amount, .descending)
        case .amountAsc: builder.sort(\.$amount, .ascending)
        case .titleAsc: builder.sort(\.$title, .ascending)
        }
        builder.sort(\.$createdAt, .descending) // stable tie-breaker

        return try await builder.all().map { try $0.toDTO() }
    }

    /// `POST /expenses` — idempotent for offline retries: re-sending the same id updates the row.
    @Sendable
    func create(req: Request) async throws -> Response {
        let userID = try req.requireUserID()
        let body = try req.content.decode(UpsertExpenseRequest.self)
        try body.validationIssues().throwIfAny()
        try await requireVisibleCategory(body.categoryID, userID: userID, on: req.db)

        if let existing = try await Expense.find(body.id, on: req.db) {
            guard existing.userID == userID else {
                throw Abort(.conflict, reason: "An expense with this id already exists.")
            }
            guard existing.deletedAt == nil else {
                throw Abort(.conflict, reason: "This expense was deleted.")
            }
            existing.apply(body)
            try await existing.save(on: req.db)
            return try jsonResponse(try existing.toDTO())
        }

        let expense = Expense()
        expense.id = body.id
        expense.userID = userID
        expense.apply(body)
        try await expense.save(on: req.db)
        return try jsonResponse(try expense.toDTO(), status: .created)
    }

    @Sendable
    func update(req: Request) async throws -> ExpenseDTO {
        let userID = try req.requireUserID()
        let expense = try await ownedExpense(req, userID: userID)
        let body = try req.content.decode(UpsertExpenseRequest.self)
        guard body.id == expense.id else { throw Abort(.badRequest, reason: "Body id does not match the URL.") }
        try body.validationIssues().throwIfAny()
        try await requireVisibleCategory(body.categoryID, userID: userID, on: req.db)
        expense.apply(body)
        try await expense.save(on: req.db)
        return try expense.toDTO()
    }

    /// Soft delete (tombstone) so other devices learn about it via delta sync. Idempotent.
    @Sendable
    func remove(req: Request) async throws -> HTTPStatus {
        let userID = try req.requireUserID()
        guard let id = req.parameters.get("id", as: UUID.self),
              let expense = try await Expense.find(id, on: req.db),
              expense.userID == userID else {
            throw Abort(.notFound, reason: "Expense not found.")
        }
        if expense.deletedAt == nil {
            expense.deletedAt = Date()
            try await expense.save(on: req.db)
        }
        return .noContent
    }

    // MARK: Helpers

    private func ownedExpense(_ req: Request, userID: UUID) async throws -> Expense {
        guard let id = req.parameters.get("id", as: UUID.self),
              let expense = try await Expense.find(id, on: req.db),
              expense.userID == userID,
              expense.deletedAt == nil else {
            throw Abort(.notFound, reason: "Expense not found.")
        }
        return expense
    }

    private func requireVisibleCategory(_ id: UUID, userID: UUID, on db: Database) async throws {
        guard let category = try await Category.find(id, on: db),
              category.deletedAt == nil,
              category.userID == nil || category.userID == userID else {
            throw Abort(.badRequest, reason: "Category does not exist.")
        }
    }
}

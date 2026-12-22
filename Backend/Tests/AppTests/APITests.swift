@testable import App
import XCTVapor
import ExpenseTrackerShared

final class APITests: XCTestCase {
    var app: Application!

    override func setUp() async throws {
        app = try await Application.make(.testing)
        try await configure(app)
    }

    override func tearDown() async throws {
        try await app.asyncShutdown()
    }

    // MARK: Helpers

    private func register(email: String = "test@example.com") async throws -> String {
        var token = ""
        try await app.test(.POST, "auth/register", beforeRequest: { req in
            try req.content.encode(RegisterRequest(email: email, password: "password123"))
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .created)
            token = try res.content.decode(AuthResponse.self).token
        })
        return token
    }

    private func authorize(_ req: inout XCTHTTPRequest, _ token: String) {
        req.headers.bearerAuthorization = BearerAuthorization(token: token)
    }

    private func sampleExpense(id: UUID = UUID(), title: String = "Phở", amount: Int64 = 50_000) -> UpsertExpenseRequest {
        UpsertExpenseRequest(id: id, title: title, amount: amount, date: Date(),
                             categoryID: DefaultCategories.all[0].id,
                             location: LocationDTO(name: "Phở Hòa", latitude: 10.78, longitude: 106.69),
                             notes: "lunch")
    }

    // MARK: Auth

    func testRegisterDuplicateLoginAndMe() async throws {
        let token = try await register()

        try await app.test(.POST, "auth/register", beforeRequest: { req in
            try req.content.encode(RegisterRequest(email: "TEST@example.com", password: "password123"))
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .conflict) // emails are case-insensitive
        })

        try await app.test(.POST, "auth/login", beforeRequest: { req in
            try req.content.encode(LoginRequest(email: "test@example.com", password: "wrong-password"))
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .unauthorized)
        })

        try await app.test(.GET, "me", beforeRequest: { req in authorize(&req, token) }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .ok)
            XCTAssertEqual(try res.content.decode(UserDTO.self).email, "test@example.com")
        })
    }

    func testWeakPasswordRejected() async throws {
        try await app.test(.POST, "auth/register", beforeRequest: { req in
            try req.content.encode(RegisterRequest(email: "a@b.com", password: "short"))
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .badRequest)
        })
    }

    func testProtectedRoutesRequireToken() async throws {
        try await app.test(.GET, "expenses", afterResponse: { res async throws in
            XCTAssertEqual(res.status, .unauthorized)
        })
    }

    // MARK: Categories

    func testDefaultCategoriesAndCustomCategory() async throws {
        let token = try await register()

        try await app.test(.GET, "categories", beforeRequest: { req in authorize(&req, token) }, afterResponse: { res async throws in
            XCTAssertEqual(try res.content.decode([CategoryDTO].self).count, 7)
        })

        try await app.test(.POST, "categories", beforeRequest: { req in
            authorize(&req, token)
            try req.content.encode(UpsertCategoryRequest(name: "Pets", icon: "pawprint.fill", colorHex: "#112233"))
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .created)
        })

        try await app.test(.POST, "categories", beforeRequest: { req in
            authorize(&req, token)
            try req.content.encode(UpsertCategoryRequest(name: "food", icon: "x", colorHex: "#112233"))
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .conflict) // clashes with predefined "Food"
        })
    }

    // MARK: Expenses

    func testExpenseLifecycleAndDeltaSync() async throws {
        let token = try await register()
        let first = sampleExpense(title: "Phở", amount: 50_000)
        let second = sampleExpense(title: "Cà phê", amount: 30_000)

        for body in [first, second] {
            try await app.test(.POST, "expenses", beforeRequest: { req in
                authorize(&req, token)
                try req.content.encode(body)
            }, afterResponse: { res async throws in
                XCTAssertEqual(res.status, .created)
            })
        }

        // Retrying the same create is idempotent.
        try await app.test(.POST, "expenses", beforeRequest: { req in
            authorize(&req, token)
            try req.content.encode(first)
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .ok)
        })

        // Filter + sort.
        try await app.test(.GET, "expenses?minAmount=40000&sort=amount_desc", beforeRequest: { req in authorize(&req, token) },
                           afterResponse: { res async throws in
            let items = try res.content.decode([ExpenseDTO].self)
            XCTAssertEqual(items.map(\.title), ["Phở"])
        })
        try await app.test(.GET, "expenses?sort=amount_asc", beforeRequest: { req in authorize(&req, token) },
                           afterResponse: { res async throws in
            XCTAssertEqual(try res.content.decode([ExpenseDTO].self).map(\.title), ["Cà phê", "Phở"])
        })

        // Update.
        var edited = first
        edited.title = "Bún bò"
        try await app.test(.PUT, "expenses/\(first.id)", beforeRequest: { req in
            authorize(&req, token)
            try req.content.encode(edited)
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .ok)
            XCTAssertEqual(try res.content.decode(ExpenseDTO.self).title, "Bún bò")
        })

        // Delete → hidden from normal list, visible as tombstone to delta sync.
        try await app.test(.DELETE, "expenses/\(second.id)", beforeRequest: { req in authorize(&req, token) },
                           afterResponse: { res async throws in
            XCTAssertEqual(res.status, .noContent)
        })
        try await app.test(.GET, "expenses", beforeRequest: { req in authorize(&req, token) }, afterResponse: { res async throws in
            XCTAssertEqual(try res.content.decode([ExpenseDTO].self).count, 1)
        })
        try await app.test(.GET, "expenses?includeDeleted=true", beforeRequest: { req in authorize(&req, token) },
                           afterResponse: { res async throws in
            let items = try res.content.decode([ExpenseDTO].self)
            XCTAssertEqual(items.count, 2)
            XCTAssertNotNil(items.first(where: { $0.id == second.id })?.deletedAt)
        })
    }

    func testExpenseValidationAndIsolation() async throws {
        let token = try await register()

        try await app.test(.POST, "expenses", beforeRequest: { req in
            authorize(&req, token)
            try req.content.encode(sampleExpense(amount: 0))
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .badRequest)
        })

        let created = sampleExpense()
        try await app.test(.POST, "expenses", beforeRequest: { req in
            authorize(&req, token)
            try req.content.encode(created)
        }, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .created)
        })

        // Another user can neither see nor delete it.
        let other = try await register(email: "other@example.com")
        try await app.test(.GET, "expenses", beforeRequest: { req in authorize(&req, other) }, afterResponse: { res async throws in
            XCTAssertTrue(try res.content.decode([ExpenseDTO].self).isEmpty)
        })
        try await app.test(.DELETE, "expenses/\(created.id)", beforeRequest: { req in authorize(&req, other) },
                           afterResponse: { res async throws in
            XCTAssertEqual(res.status, .notFound)
        })
    }
}

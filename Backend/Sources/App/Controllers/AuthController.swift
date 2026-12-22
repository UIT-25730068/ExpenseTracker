import Fluent
import Vapor
import ExpenseTrackerShared

struct AuthController: RouteCollection {
    func boot(routes: RoutesBuilder) throws {
        let auth = routes.grouped("auth")
        auth.post("register", use: register)
        auth.post("login", use: login)
    }

    @Sendable
    func register(req: Request) async throws -> Response {
        let body = try req.content.decode(RegisterRequest.self)
        try body.validationIssues().throwIfAny()
        let email = ValidationRules.normalizedEmail(body.email)

        guard try await User.query(on: req.db).filter(\.$email == email).first() == nil else {
            throw Abort(.conflict, reason: "This email is already registered.")
        }

        let user = User(email: email, passwordHash: try Bcrypt.hash(body.password))
        do {
            try await user.save(on: req.db)
        } catch let error as DatabaseError where error.isConstraintFailure {
            // Lost a race with a concurrent registration of the same email.
            throw Abort(.conflict, reason: "This email is already registered.")
        }
        return try jsonResponse(try makeAuthResponse(for: user, on: req), status: .created)
    }

    @Sendable
    func login(req: Request) async throws -> AuthResponse {
        let body = try req.content.decode(LoginRequest.self)
        try body.validationIssues().throwIfAny()
        let email = ValidationRules.normalizedEmail(body.email)

        guard let user = try await User.query(on: req.db).filter(\.$email == email).first(),
              try Bcrypt.verify(body.password, created: user.passwordHash) else {
            // Same message for unknown email and wrong password.
            throw Abort(.unauthorized, reason: "Invalid email or password.")
        }
        return try makeAuthResponse(for: user, on: req)
    }

    private func makeAuthResponse(for user: User, on req: Request) throws -> AuthResponse {
        let token = try req.jwt.sign(UserPayload(userID: try user.requireID()))
        return AuthResponse(token: token, user: try user.toDTO())
    }
}

/// `GET /me` — lets the app validate a stored token on launch.
struct MeController: RouteCollection {
    func boot(routes: RoutesBuilder) throws {
        routes.get("me", use: me)
    }

    @Sendable
    func me(req: Request) async throws -> UserDTO {
        let userID = try req.requireUserID()
        guard let user = try await User.find(userID, on: req.db) else {
            throw Abort(.unauthorized, reason: "Account no longer exists.")
        }
        return try user.toDTO()
    }
}

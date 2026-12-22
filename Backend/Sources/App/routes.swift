import Vapor

func routes(_ app: Application) throws {
    app.get("health") { _ in ["status": "ok"] }

    try app.register(collection: AuthController())

    // Everything below requires a valid Bearer token.
    let protected = app
        .grouped(JWTUserAuthenticator())
        .grouped(UserPayload.guardMiddleware())
    try protected.register(collection: MeController())
    try protected.register(collection: CategoryController())
    try protected.register(collection: ExpenseController())
}

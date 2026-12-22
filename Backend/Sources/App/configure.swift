import Fluent
import FluentSQLiteDriver
import JWT
import Vapor
import ExpenseTrackerShared

public func configure(_ app: Application) async throws {
    // Same JSON/date convention as the iOS client (ISO-8601 with milliseconds).
    ContentConfiguration.global.use(encoder: APICoding.makeEncoder(), for: .json)
    ContentConfiguration.global.use(decoder: APICoding.makeDecoder(), for: .json)

    // Database: SQLite so the project runs locally with zero setup.
    if app.environment == .testing {
        app.databases.use(.sqlite(.memory), as: .sqlite)
    } else {
        app.databases.use(.sqlite(.file(Environment.get("DATABASE_PATH") ?? "expense-tracker.sqlite")), as: .sqlite)
    }

    // JWT signing key. Override JWT_SECRET outside local development.
    let secret = Environment.get("JWT_SECRET") ?? "dev-only-secret-change-me"
    if app.environment == .production && Environment.get("JWT_SECRET") == nil {
        fatalError("JWT_SECRET must be set in production.")
    }
    app.jwt.signers.use(.hs256(key: secret))

    // Listen on all interfaces so a physical device on the same Wi-Fi can reach the API.
    app.http.server.configuration.hostname = Environment.get("HOST") ?? "0.0.0.0"

    app.migrations.add(CreateUser())
    app.migrations.add(CreateCategory())
    app.migrations.add(CreateExpense())
    app.migrations.add(SeedDefaultCategories())
    try await app.autoMigrate()

    try routes(app)
}

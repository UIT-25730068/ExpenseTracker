@testable import App
import XCTVapor

final class HealthTests: XCTestCase {
    func testHealthEndpoint() async throws {
        let app = try await Application.make(.testing)
        do {
            try await configure(app)
            try await app.test(.GET, "health", afterResponse: { res async throws in
                XCTAssertEqual(res.status, .ok)
            })
        } catch {
            try await app.asyncShutdown()
            throw error
        }
        try await app.asyncShutdown()
    }
}

import Foundation
import ExpenseTrackerShared

enum HTTPMethod: String, Sendable {
    case get = "GET", post = "POST", put = "PUT", delete = "DELETE"
}

struct Endpoint: Sendable {
    var method: HTTPMethod
    var path: String
    var queryItems: [URLQueryItem] = []
    var body: Data?
    var requiresAuth: Bool = true

    static func json<Body: Encodable>(_ method: HTTPMethod, _ path: String, _ body: Body,
                                      requiresAuth: Bool = true) throws -> Endpoint {
        Endpoint(method: method, path: path, body: try APICoding.makeEncoder().encode(body), requiresAuth: requiresAuth)
    }
}

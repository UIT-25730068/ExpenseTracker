import Foundation

enum APIError: Error {
    case invalidResponse
    case transport(URLError)
    case unauthorized(message: String?)
    case http(status: Int, message: String?)
    case decoding(Error)
}

extension Notification.Name {
    /// Posted when an authenticated request comes back 401 (expired/invalid token).
    static let sessionExpired = Notification.Name("ExpenseTracker.sessionExpired")
}

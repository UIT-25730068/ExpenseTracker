import Foundation
import ExpenseTrackerShared

enum DomainError: Error, Equatable {
    case validation([ValidationIssue])
    /// Form-level validation, keyed by field.
    case invalidInput([ExpenseField: String])
    case invalidCredentials
    case sessionExpired
    case offline
    case conflict(String)
    case server(String)
    case unknown

    var userMessage: String {
        switch self {
        case .validation(let issues): return issues.map(\.message).joined(separator: "\n")
        case .invalidInput(let fields): return fields.values.sorted().joined(separator: "\n")
        case .invalidCredentials: return "Invalid email or password."
        case .sessionExpired: return "Your session has expired. Please sign in again."
        case .offline: return "Can't reach the server. Check your connection and try again."
        case .conflict(let message), .server(let message): return message
        case .unknown: return "Something went wrong. Please try again."
        }
    }
}

extension Error {
    var userMessage: String {
        (self as? DomainError)?.userMessage ?? DomainError.unknown.userMessage
    }
}

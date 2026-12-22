import Foundation

public struct RegisterRequest: Codable, Sendable, Equatable {
    public var email: String
    public var password: String
    public init(email: String, password: String) {
        self.email = email
        self.password = password
    }
}

public struct LoginRequest: Codable, Sendable, Equatable {
    public var email: String
    public var password: String
    public init(email: String, password: String) {
        self.email = email
        self.password = password
    }
}

public struct UserDTO: Codable, Sendable, Equatable, Identifiable {
    public var id: UUID
    public var email: String
    public init(id: UUID, email: String) {
        self.id = id
        self.email = email
    }
}

public struct AuthResponse: Codable, Sendable, Equatable {
    public var token: String
    public var user: UserDTO
    public init(token: String, user: UserDTO) {
        self.token = token
        self.user = user
    }
}

/// Matches Vapor's default error body: `{"error": true, "reason": "..."}`.
public struct ErrorResponse: Codable, Sendable, Equatable {
    public var error: Bool
    public var reason: String
    public init(error: Bool = true, reason: String) {
        self.error = error
        self.reason = reason
    }
}

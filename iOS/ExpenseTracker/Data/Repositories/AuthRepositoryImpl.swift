import Foundation
import ExpenseTrackerShared

final class AuthRepositoryImpl: AuthRepository, @unchecked Sendable {
    private let api: APIClient
    private let tokenStore: TokenStore
    private let defaults: UserDefaults
    private static let cachedUserKey = "ExpenseTracker.cachedUser"

    init(api: APIClient, tokenStore: TokenStore, defaults: UserDefaults = .standard) {
        self.api = api
        self.tokenStore = tokenStore
        self.defaults = defaults
    }

    func register(email: String, password: String) async throws -> User {
        do {
            let response = try await api.send(try .register(RegisterRequest(email: email, password: password)),
                                              as: AuthResponse.self)
            return try startSession(response)
        } catch {
            throw DomainError(error)
        }
    }

    func login(email: String, password: String) async throws -> User {
        do {
            let response = try await api.send(try .login(LoginRequest(email: email, password: password)),
                                              as: AuthResponse.self)
            return try startSession(response)
        } catch APIError.unauthorized {
            throw DomainError.invalidCredentials
        } catch {
            throw DomainError(error)
        }
    }

    func currentUser() async throws -> User? {
        guard tokenStore.token() != nil else { return nil }
        do {
            let dto = try await api.send(.me, as: UserDTO.self)
            let user = User(dto: dto)
            cache(user)
            return user
        } catch APIError.unauthorized {
            endSession()
            return nil
        } catch {
            // Offline or server hiccup: keep the user signed in with the cached profile.
            if let cached = cachedUser() { return cached }
            throw DomainError(error)
        }
    }

    func logout() async {
        endSession()
    }

    // MARK: Session helpers

    private func startSession(_ response: AuthResponse) throws -> User {
        try tokenStore.save(token: response.token)
        let user = User(dto: response.user)
        cache(user)
        return user
    }

    private func endSession() {
        tokenStore.clear()
        defaults.removeObject(forKey: Self.cachedUserKey)
    }

    private func cache(_ user: User) {
        if let data = try? JSONEncoder().encode(user) { defaults.set(data, forKey: Self.cachedUserKey) }
    }

    private func cachedUser() -> User? {
        defaults.data(forKey: Self.cachedUserKey).flatMap { try? JSONDecoder().decode(User.self, from: $0) }
    }
}

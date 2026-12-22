import Foundation
import ExpenseTrackerShared

struct LoginUseCase: Sendable {
    let auth: AuthRepository

    func callAsFunction(email: String, password: String) async throws -> User {
        let issues = LoginRequest(email: email, password: password).validationIssues()
        guard issues.isEmpty else { throw DomainError.validation(issues) }
        return try await auth.login(email: ValidationRules.normalizedEmail(email), password: password)
    }
}

struct RegisterUseCase: Sendable {
    let auth: AuthRepository

    func callAsFunction(email: String, password: String) async throws -> User {
        let issues = RegisterRequest(email: email, password: password).validationIssues()
        guard issues.isEmpty else { throw DomainError.validation(issues) }
        return try await auth.register(email: ValidationRules.normalizedEmail(email), password: password)
    }
}

struct RestoreSessionUseCase: Sendable {
    let auth: AuthRepository
    func callAsFunction() async throws -> User? { try await auth.currentUser() }
}

struct LogoutUseCase: Sendable {
    let auth: AuthRepository
    let cleaner: LocalDataCleaner

    func callAsFunction() async {
        await auth.logout()
        await cleaner.wipe()
    }
}

import Foundation
import Observation
import ExpenseTrackerShared

@MainActor
@Observable
final class AuthViewModel {
    enum Mode: String, CaseIterable, Identifiable {
        case login = "Sign In"
        case register = "Create Account"
        var id: String { rawValue }
    }

    var mode: Mode = .login
    var email = ""
    var password = ""
    var confirmPassword = ""

    private(set) var isLoading = false
    private(set) var emailError: String?
    private(set) var passwordError: String?
    private(set) var confirmPasswordError: String?
    private(set) var formError: String?

    private let login: LoginUseCase
    private let register: RegisterUseCase
    private let onAuthenticated: @MainActor (User) -> Void

    init(login: LoginUseCase, register: RegisterUseCase, onAuthenticated: @escaping @MainActor (User) -> Void) {
        self.login = login
        self.register = register
        self.onAuthenticated = onAuthenticated
    }

    var canSubmit: Bool {
        !isLoading && !email.isEmpty && !password.isEmpty && (mode == .login || !confirmPassword.isEmpty)
    }

    func modeChanged() {
        clearErrors()
        confirmPassword = ""
    }

    func submit() async {
        clearErrors()
        guard validateInline() else { return }

        isLoading = true
        defer { isLoading = false }
        do {
            let user: User
            switch mode {
            case .login: user = try await login(email: email, password: password)
            case .register: user = try await register(email: email, password: password)
            }
            onAuthenticated(user)
        } catch {
            formError = error.userMessage
        }
    }

    // MARK: Validation (same rules as the server — they live in the shared package)

    private func validateInline() -> Bool {
        emailError = ValidationRules.validateEmail(email).first?.message
        switch mode {
        case .login:
            passwordError = password.isEmpty ? "Password is required." : nil
        case .register:
            passwordError = ValidationRules.validatePassword(password).first?.message
            confirmPasswordError = confirmPassword == password ? nil : "Passwords do not match."
        }
        return emailError == nil && passwordError == nil && confirmPasswordError == nil
    }

    private func clearErrors() {
        emailError = nil
        passwordError = nil
        confirmPasswordError = nil
        formError = nil
    }
}

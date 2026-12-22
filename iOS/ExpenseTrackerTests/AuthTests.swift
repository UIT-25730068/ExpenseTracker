import XCTest
import ExpenseTrackerShared
@testable import ExpenseTracker

final class AuthRepositoryStub: AuthRepository, @unchecked Sendable {
    var loginResult: Result<User, Error> = .success(User(id: UUID(), email: "a@b.com"))
    var registerResult: Result<User, Error> = .success(User(id: UUID(), email: "a@b.com"))
    private(set) var loginCalls: [(email: String, password: String)] = []
    private(set) var registerCalls = 0

    func register(email: String, password: String) async throws -> User {
        registerCalls += 1
        return try registerResult.get()
    }

    func login(email: String, password: String) async throws -> User {
        loginCalls.append((email, password))
        return try loginResult.get()
    }

    func currentUser() async throws -> User? { nil }
    func logout() async {}
}

final class LoginUseCaseTests: XCTestCase {
    func testInvalidEmailNeverReachesRepository() async {
        let repo = AuthRepositoryStub()
        do {
            _ = try await LoginUseCase(auth: repo)(email: "nope", password: "secret123")
            XCTFail("expected validation error")
        } catch {
            XCTAssertEqual(error as? DomainError, .validation([.emailInvalid]))
        }
        XCTAssertTrue(repo.loginCalls.isEmpty)
    }

    func testEmailIsNormalized() async throws {
        let repo = AuthRepositoryStub()
        _ = try await LoginUseCase(auth: repo)(email: "  USER@Example.COM ", password: "secret123")
        XCTAssertEqual(repo.loginCalls.first?.email, "user@example.com")
    }

    func testRepositoryErrorsPropagate() async {
        let repo = AuthRepositoryStub()
        repo.loginResult = .failure(DomainError.invalidCredentials)
        do {
            _ = try await LoginUseCase(auth: repo)(email: "a@b.com", password: "secret123")
            XCTFail("expected failure")
        } catch {
            XCTAssertEqual(error as? DomainError, .invalidCredentials)
        }
    }

    func testRegisterEnforcesPasswordLength() async {
        let repo = AuthRepositoryStub()
        do {
            _ = try await RegisterUseCase(auth: repo)(email: "a@b.com", password: "short")
            XCTFail("expected validation error")
        } catch {
            XCTAssertEqual(error as? DomainError, .validation([.passwordTooShort(min: 8)]))
        }
        XCTAssertEqual(repo.registerCalls, 0)
    }
}

@MainActor
final class AuthViewModelTests: XCTestCase {
    private func makeViewModel(repo: AuthRepositoryStub, onAuth: @escaping @MainActor (User) -> Void = { _ in }) -> AuthViewModel {
        AuthViewModel(login: LoginUseCase(auth: repo), register: RegisterUseCase(auth: repo), onAuthenticated: onAuth)
    }

    func testPasswordMismatchBlocksRegistration() async {
        let repo = AuthRepositoryStub()
        let vm = makeViewModel(repo: repo)
        vm.mode = .register
        vm.email = "a@b.com"
        vm.password = "password123"
        vm.confirmPassword = "different123"
        await vm.submit()
        XCTAssertEqual(vm.confirmPasswordError, "Passwords do not match.")
        XCTAssertEqual(repo.registerCalls, 0)
    }

    func testSuccessfulLoginNotifiesCaller() async {
        let repo = AuthRepositoryStub()
        var signedInEmail: String?
        let vm = makeViewModel(repo: repo) { signedInEmail = $0.email }
        vm.email = "a@b.com"
        vm.password = "password123"
        await vm.submit()
        XCTAssertEqual(signedInEmail, "a@b.com")
        XCTAssertNil(vm.formError)
        XCTAssertFalse(vm.isLoading)
    }

    func testServerErrorIsShownAsFormError() async {
        let repo = AuthRepositoryStub()
        repo.loginResult = .failure(DomainError.invalidCredentials)
        let vm = makeViewModel(repo: repo)
        vm.email = "a@b.com"
        vm.password = "password123"
        await vm.submit()
        XCTAssertEqual(vm.formError, "Invalid email or password.")
    }
}

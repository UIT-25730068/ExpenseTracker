import Foundation
import Observation

/// App-level auth state: restoring → signed out / signed in.
@MainActor
@Observable
final class SessionViewModel {
    enum State: Equatable {
        case restoring
        case signedOut
        case signedIn(User)
    }

    private(set) var state: State = .restoring

    private let restore: RestoreSessionUseCase
    private let logout: LogoutUseCase

    init(restore: RestoreSessionUseCase, logout: LogoutUseCase) {
        self.restore = restore
        self.logout = logout
    }

    func restoreSession() async {
        do {
            if let user = try await restore() {
                state = .signedIn(user)
            } else {
                state = .signedOut
            }
        } catch {
            state = .signedOut
        }
    }

    func didSignIn(_ user: User) {
        state = .signedIn(user)
    }

    func signOut() async {
        await logout()
        state = .signedOut
    }

    /// Any authenticated request that gets a 401 signs the user out.
    func observeSessionExpiry() async {
        for await _ in NotificationCenter.default.notifications(named: .sessionExpired) {
            if case .signedIn = state { await signOut() }
        }
    }
}

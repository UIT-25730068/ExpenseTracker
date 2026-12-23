import Foundation
import Observation

/// App-level auth state: restoring → signed out / signed in. Also starts/stops background sync.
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
    private let sync: SyncService

    init(restore: RestoreSessionUseCase, logout: LogoutUseCase, sync: SyncService) {
        self.restore = restore
        self.logout = logout
        self.sync = sync
    }

    func restoreSession() async {
        do {
            if let user = try await restore() {
                state = .signedIn(user)
                await sync.start()
            } else {
                state = .signedOut
            }
        } catch {
            state = .signedOut
        }
    }

    func didSignIn(_ user: User) {
        state = .signedIn(user)
        Task { await sync.start() }
    }

    func signOut() async {
        await sync.stop() // before wiping, so an in-flight sync cannot write into the cleared store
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

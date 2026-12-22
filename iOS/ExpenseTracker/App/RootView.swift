import SwiftUI

@MainActor
struct RootView: View {
    let container: AppContainer
    @State private var session: SessionViewModel

    init(container: AppContainer) {
        self.container = container
        _session = State(initialValue: container.makeSessionViewModel())
    }

    var body: some View {
        Group {
            switch session.state {
            case .restoring:
                ProgressView("Loading…")
            case .signedOut:
                AuthView(viewModel: container.makeAuthViewModel { user in session.didSignIn(user) })
            case .signedIn(let user):
                ExpenseListView(viewModel: container.makeExpenseListViewModel(), user: user) {
                    Task { await session.signOut() }
                }
            }
        }
        .animation(.default, value: session.state)
        .task { await session.restoreSession() }
        .task { await session.observeSessionExpiry() }
    }
}

import Foundation
import SwiftData

/// Composition root: the only place that knows concrete types. Everything else depends on protocols.
final class AppContainer {
    let tokenStore: TokenStore
    let apiClient: APIClient
    let localStore: LocalStore
    let authRepository: AuthRepository
    let categoryRepository: CategoryRepository
    let expenseRepository: ExpenseRepository

    init(baseURL: URL, tokenStore: TokenStore, modelContainer: ModelContainer) {
        let api = URLSessionAPIClient(baseURL: baseURL, tokenStore: tokenStore)
        let store = LocalStore(modelContainer: modelContainer)
        self.tokenStore = tokenStore
        self.apiClient = api
        self.localStore = store
        self.authRepository = AuthRepositoryImpl(api: api, tokenStore: tokenStore)
        self.categoryRepository = CategoryRepositoryImpl(api: api, store: store)
        self.expenseRepository = ExpenseRepositoryImpl(api: api, store: store)
    }

    static func live() -> AppContainer {
        do {
            let modelContainer = try ModelContainer(for: ExpenseRecord.self, CategoryRecord.self)
            return AppContainer(baseURL: AppConfig.apiBaseURL, tokenStore: KeychainTokenStore(),
                                modelContainer: modelContainer)
        } catch {
            fatalError("Could not create the local database: \(error)")
        }
    }

    // MARK: View-model factories

    @MainActor
    func makeSessionViewModel() -> SessionViewModel {
        SessionViewModel(restore: RestoreSessionUseCase(auth: authRepository),
                         logout: LogoutUseCase(auth: authRepository, cleaner: localStore))
    }

    @MainActor
    func makeAuthViewModel(onAuthenticated: @escaping @MainActor (User) -> Void) -> AuthViewModel {
        AuthViewModel(login: LoginUseCase(auth: authRepository),
                      register: RegisterUseCase(auth: authRepository),
                      onAuthenticated: onAuthenticated)
    }

    @MainActor
    func makeExpenseListViewModel() -> ExpenseListViewModel {
        ExpenseListViewModel(getExpenses: GetExpensesUseCase(expenses: expenseRepository),
                             getCategories: GetCategoriesUseCase(categories: categoryRepository),
                             sync: SyncUseCase(categories: categoryRepository, expenses: expenseRepository),
                             deleteExpense: DeleteExpenseUseCase(expenses: expenseRepository))
    }
}

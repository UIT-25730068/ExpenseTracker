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
    let syncService: SyncService

    init(baseURL: URL, tokenStore: TokenStore, modelContainer: ModelContainer,
         monitor: ConnectivityMonitor = NWPathConnectivityMonitor()) {
        let api = URLSessionAPIClient(baseURL: baseURL, tokenStore: tokenStore)
        let store = LocalStore(modelContainer: modelContainer)
        let categories = CategoryRepositoryImpl(api: api, store: store)
        let expenses = ExpenseRepositoryImpl(api: api, store: store)
        self.tokenStore = tokenStore
        self.apiClient = api
        self.localStore = store
        self.authRepository = AuthRepositoryImpl(api: api, tokenStore: tokenStore)
        self.categoryRepository = categories
        self.expenseRepository = expenses
        self.syncService = SyncEngine(categories: categories, expenses: expenses, monitor: monitor)
    }

    static func live() -> AppContainer {
        do {
            let modelContainer = try ModelContainer(for: ExpenseRecord.self, CategoryRecord.self)
            return AppContainer(baseURL: AppConfig.apiBaseURL, tokenStore: KeychainTokenStore(),
                                modelContainer: modelContainer)
        } catch {
            fatalError("Could not create the local database: \(error). If you ran an older build, delete the app from the simulator and run again.")
        }
    }

    // MARK: View-model factories

    @MainActor
    func makeSessionViewModel() -> SessionViewModel {
        SessionViewModel(restore: RestoreSessionUseCase(auth: authRepository),
                         logout: LogoutUseCase(auth: authRepository, cleaner: localStore),
                         sync: syncService)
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
                             deleteExpense: DeleteExpenseUseCase(expenses: expenseRepository),
                             requestSync: RequestSyncUseCase(sync: syncService),
                             observeSyncState: ObserveSyncStateUseCase(sync: syncService))
    }

    @MainActor
    func makeExpenseFormViewModel(editing expense: Expense?,
                                  onSaved: @escaping @MainActor () async -> Void) -> ExpenseFormViewModel {
        ExpenseFormViewModel(editing: expense,
                             getCategories: GetCategoriesUseCase(categories: categoryRepository),
                             saveExpense: SaveExpenseUseCase(expenses: expenseRepository),
                             makeNewCategoryViewModel: { [self] in makeNewCategoryViewModel() },
                             onSaved: onSaved)
    }

    @MainActor
    func makeNewCategoryViewModel() -> NewCategoryViewModel {
        NewCategoryViewModel(createCategory: CreateCategoryUseCase(categories: categoryRepository))
    }

    @MainActor
    func makeManageCategoriesViewModel(onChanged: @escaping @MainActor () async -> Void) -> ManageCategoriesViewModel {
        ManageCategoriesViewModel(getCategories: GetCategoriesUseCase(categories: categoryRepository),
                                  getExpenses: GetExpensesUseCase(expenses: expenseRepository),
                                  deleteCategory: DeleteCategoryUseCase(categories: categoryRepository),
                                  onChanged: onChanged)
    }
}

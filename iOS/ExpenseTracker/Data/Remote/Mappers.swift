import Foundation
import ExpenseTrackerShared

extension User {
    init(dto: UserDTO) { self.init(id: dto.id, email: dto.email) }
}

extension ExpenseCategory {
    init(dto: CategoryDTO) {
        self.init(id: dto.id, name: dto.name, icon: dto.icon, colorHex: dto.colorHex, isDefault: dto.isDefault)
    }
}

extension UpsertCategoryRequest {
    init(category: ExpenseCategory) {
        self.init(id: category.id, name: category.name, icon: category.icon, colorHex: category.colorHex)
    }
}

extension ExpenseLocation {
    init(dto: LocationDTO) {
        self.init(name: dto.name, latitude: dto.latitude, longitude: dto.longitude, address: dto.address)
    }
}

extension UpsertExpenseRequest {
    init(expense: Expense) {
        self.init(id: expense.id, title: expense.title, amount: expense.amount, date: expense.date,
                  categoryID: expense.categoryID,
                  location: expense.location.map {
                      LocationDTO(name: $0.name, latitude: $0.latitude, longitude: $0.longitude, address: $0.address)
                  },
                  notes: expense.notes)
    }
}

extension DomainError {
    /// Translates transport-level failures into errors the UI can speak about.
    init(_ error: Error) {
        if let domain = error as? DomainError { self = domain; return }
        guard let api = error as? APIError else { self = .unknown; return }
        switch api {
        case .transport(let urlError):
            switch urlError.code {
            case .notConnectedToInternet, .networkConnectionLost, .timedOut, .cannotConnectToHost,
                 .cannotFindHost, .dnsLookupFailed, .dataNotAllowed, .internationalRoamingOff:
                self = .offline
            default:
                self = .server(urlError.localizedDescription)
            }
        case .unauthorized:
            self = .sessionExpired
        case .http(let status, let message):
            switch status {
            case 409: self = .conflict(message ?? "This item conflicts with existing data.")
            case 400..<500: self = .server(message ?? "The request was rejected (\(status)).")
            default: self = .server("The server had a problem (\(status)). Please try again.")
            }
        case .invalidResponse, .decoding:
            self = .unknown
        }
    }
}

import Fluent
import Vapor
import ExpenseTrackerShared

// MARK: - DTOs are plain Codable in the shared package; make them Vapor `Content` here.
extension RegisterRequest: Content {}
extension LoginRequest: Content {}
extension UserDTO: Content {}
extension AuthResponse: Content {}
extension CategoryDTO: Content {}
extension UpsertCategoryRequest: Content {}
extension ExpenseDTO: Content {}
extension UpsertExpenseRequest: Content {}

// MARK: - Validation → HTTP 400
extension Array where Element == ValidationIssue {
    func throwIfAny() throws {
        guard !isEmpty else { return }
        throw Abort(.badRequest, reason: map(\.message).joined(separator: " "))
    }
}

// MARK: - Responses
func jsonResponse<T: Content>(_ value: T, status: HTTPStatus = .ok) throws -> Response {
    let response = Response(status: status)
    try response.content.encode(value, as: .json)
    return response
}

// MARK: - Model → DTO
extension User {
    func toDTO() throws -> UserDTO { UserDTO(id: try requireID(), email: email) }
}

extension Category {
    func toDTO() throws -> CategoryDTO {
        CategoryDTO(id: try requireID(), name: name, icon: icon, colorHex: colorHex, isDefault: isDefault)
    }
}

extension Expense {
    func toDTO() throws -> ExpenseDTO {
        var location: LocationDTO?
        if let name = locationName, let latitude, let longitude {
            location = LocationDTO(name: name, latitude: latitude, longitude: longitude, address: locationAddress)
        }
        let created = createdAt ?? Date()
        return ExpenseDTO(id: try requireID(), title: title, amount: amount, date: date, categoryID: categoryID,
                          location: location, notes: notes, createdAt: created,
                          updatedAt: updatedAt ?? created, deletedAt: deletedAt)
    }

    func apply(_ request: UpsertExpenseRequest) {
        title = request.title.trimmingCharacters(in: .whitespacesAndNewlines)
        amount = request.amount
        date = request.date
        categoryID = request.categoryID
        locationName = request.location?.name.trimmingCharacters(in: .whitespacesAndNewlines)
        locationAddress = request.location?.address
        latitude = request.location?.latitude
        longitude = request.location?.longitude
        let trimmedNotes = request.notes?.trimmingCharacters(in: .whitespacesAndNewlines)
        notes = (trimmedNotes?.isEmpty ?? true) ? nil : trimmedNotes
    }
}

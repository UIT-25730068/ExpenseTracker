import Foundation
import Observation

@MainActor
@Observable
final class NewCategoryViewModel {
    static let icons = [
        "cart.fill", "fork.knife", "cup.and.saucer.fill", "car.fill", "bus.fill", "fuelpump.fill",
        "house.fill", "bolt.fill", "wifi", "tv.fill", "gamecontroller.fill", "film.fill",
        "music.note", "book.fill", "graduationcap.fill", "cross.case.fill", "pills.fill", "pawprint.fill",
        "gift.fill", "airplane", "tshirt.fill", "scissors", "wrench.and.screwdriver.fill", "dumbbell.fill"
    ]

    static let colors = [
        "#FF3B30", "#FF9500", "#FFCC00", "#34C759", "#00C7BE", "#30B0C7",
        "#007AFF", "#5856D6", "#AF52DE", "#FF2D55", "#A2845E", "#8E8E93"
    ]

    var name = ""
    var icon: String
    var colorHex: String
    private(set) var errorMessage: String?
    private(set) var isSaving = false

    private let createCategory: CreateCategoryUseCase

    init(createCategory: CreateCategoryUseCase) {
        self.createCategory = createCategory
        self.icon = Self.icons[0]
        self.colorHex = Self.colors[6]
    }

    func clearError() {
        errorMessage = nil
    }

    /// The created category, or `nil` when validation/saving failed (see `errorMessage`).
    func save() async -> ExpenseCategory? {
        errorMessage = nil
        isSaving = true
        defer { isSaving = false }
        do {
            return try await createCategory(name: name, icon: icon, colorHex: colorHex)
        } catch {
            errorMessage = error.userMessage
            return nil
        }
    }
}

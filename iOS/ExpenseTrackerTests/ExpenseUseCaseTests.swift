import XCTest
import ExpenseTrackerShared
@testable import ExpenseTracker

final class ExpenseValidatorTests: XCTestCase {
    private func draft(title: String = "Phở", amount: Int64? = 50_000, date: Date = Date(),
                       category: UUID? = foodCategoryID, notes: String = "") -> ExpenseDraft {
        ExpenseDraft(id: nil, title: title, amount: amount, date: date, categoryID: category, location: nil, notes: notes)
    }

    func testValidDraftHasNoErrors() {
        XCTAssertTrue(ExpenseValidator.validate(draft()).isEmpty)
    }

    func testMissingFieldsAreReportedPerField() {
        let errors = ExpenseValidator.validate(draft(title: "   ", amount: nil, category: nil))
        XCTAssertNotNil(errors[.title])
        XCTAssertEqual(errors[.amount], "Enter a valid amount.")
        XCTAssertEqual(errors[.category], "Choose a category.")
    }

    func testZeroAmountAndLongNotesAndFarFutureDate() {
        let tooLong = String(repeating: "x", count: ValidationRules.maxNotesLength + 1)
        let farFuture = Date().addingTimeInterval(86_400 * 800)
        let errors = ExpenseValidator.validate(draft(amount: 0, date: farFuture, notes: tooLong))
        XCTAssertNotNil(errors[.amount])
        XCTAssertNotNil(errors[.notes])
        XCTAssertNotNil(errors[.date])
    }

    func testFutureDateWithinAYearIsAllowed() {
        let nextMonth = Date().addingTimeInterval(86_400 * 30)
        XCTAssertNil(ExpenseValidator.validate(draft(date: nextMonth))[.date])
    }
}

final class SaveExpenseUseCaseTests: XCTestCase {
    func testSavesTrimmedExpenseAsPending() async throws {
        let repo = ExpenseRepositoryMock()
        let draft = ExpenseDraft(id: nil, title: "  Phở bò  ", amount: 65_000, date: Date(),
                                 categoryID: foodCategoryID, location: nil, notes: "   ")
        let saved = try await SaveExpenseUseCase(expenses: repo)(draft)

        XCTAssertEqual(saved.title, "Phở bò")
        XCTAssertNil(saved.notes) // blank notes are dropped
        XCTAssertEqual(saved.syncStatus, .pendingUpsert)
        XCTAssertEqual(repo.stored.count, 1)
    }

    func testEditingKeepsTheSameId() async throws {
        let repo = ExpenseRepositoryMock()
        let id = UUID()
        let draft = ExpenseDraft(id: id, title: "Cà phê", amount: 35_000, date: Date(),
                                 categoryID: foodCategoryID, location: nil, notes: "")
        let saved = try await SaveExpenseUseCase(expenses: repo)(draft)
        XCTAssertEqual(saved.id, id)
    }

    func testInvalidDraftNeverReachesTheRepository() async {
        let repo = ExpenseRepositoryMock()
        let draft = ExpenseDraft(id: nil, title: "", amount: nil, date: Date(), categoryID: nil, location: nil, notes: "")
        do {
            _ = try await SaveExpenseUseCase(expenses: repo)(draft)
            XCTFail("expected a validation error")
        } catch DomainError.invalidInput(let fields) {
            XCTAssertNotNil(fields[.title])
            XCTAssertNotNil(fields[.amount])
            XCTAssertNotNil(fields[.category])
        } catch {
            XCTFail("unexpected error: \(error)")
        }
        XCTAssertTrue(repo.stored.isEmpty)
    }
}

final class CategoryUseCaseTests: XCTestCase {
    func testCreatesPendingCustomCategory() async throws {
        let repo = CategoryRepositoryMock()
        let created = try await CreateCategoryUseCase(categories: repo)(name: " Pets ", icon: "pawprint.fill", colorHex: "#ff3b30")
        XCTAssertEqual(created.name, "Pets")
        XCTAssertEqual(created.colorHex, "#FF3B30")
        XCTAssertFalse(created.isDefault)
        XCTAssertEqual(created.syncStatus, .pendingUpsert)
        XCTAssertTrue(repo.stored.contains { $0.id == created.id })
    }

    func testDuplicateNamesAreRejectedIgnoringCase() async {
        let repo = CategoryRepositoryMock()
        do {
            _ = try await CreateCategoryUseCase(categories: repo)(name: "food", icon: "fork.knife", colorHex: "#FF9500")
            XCTFail("expected a conflict")
        } catch {
            guard case DomainError.conflict = error else { return XCTFail("unexpected error: \(error)") }
        }
    }

    func testInvalidInputIsRejected() async {
        let repo = CategoryRepositoryMock()
        do {
            _ = try await CreateCategoryUseCase(categories: repo)(name: "", icon: "", colorHex: "red")
            XCTFail("expected validation errors")
        } catch DomainError.validation(let issues) {
            XCTAssertTrue(issues.contains(.categoryNameEmpty))
            XCTAssertTrue(issues.contains(.colorInvalid))
        } catch {
            XCTFail("unexpected error: \(error)")
        }
    }

    func testPredefinedCategoriesCannotBeDeleted() async {
        let repo = CategoryRepositoryMock()
        let food = repo.stored[0]
        do {
            try await DeleteCategoryUseCase(categories: repo)(food, reassignTo: nil)
            XCTFail("expected a conflict")
        } catch {
            guard case DomainError.conflict = error else { return XCTFail("unexpected error: \(error)") }
        }
        XCTAssertTrue(repo.stored.contains { $0.id == food.id })
    }
}

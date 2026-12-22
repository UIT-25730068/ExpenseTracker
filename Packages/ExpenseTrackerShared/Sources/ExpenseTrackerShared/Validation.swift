import Foundation

public enum ValidationIssue: Error, Equatable, Sendable {
    case emailInvalid
    case passwordTooShort(min: Int)
    case passwordTooLong(max: Int)
    case titleEmpty
    case titleTooLong(max: Int)
    case amountNotPositive
    case amountTooLarge(max: Int64)
    case dateOutOfRange
    case notesTooLong(max: Int)
    case locationInvalid
    case categoryNameEmpty
    case categoryNameTooLong(max: Int)
    case categoryIconEmpty
    case colorInvalid

    public var message: String {
        switch self {
        case .emailInvalid: return "Please enter a valid email address."
        case .passwordTooShort(let min): return "Password must be at least \(min) characters."
        case .passwordTooLong(let max): return "Password must be at most \(max) characters."
        case .titleEmpty: return "Title is required."
        case .titleTooLong(let max): return "Title must be at most \(max) characters."
        case .amountNotPositive: return "Amount must be greater than zero."
        case .amountTooLarge(let max): return "Amount must not exceed \(max)."
        case .dateOutOfRange: return "Date is out of the allowed range."
        case .notesTooLong(let max): return "Notes must be at most \(max) characters."
        case .locationInvalid: return "Location is invalid."
        case .categoryNameEmpty: return "Category name is required."
        case .categoryNameTooLong(let max): return "Category name must be at most \(max) characters."
        case .categoryIconEmpty: return "Category icon is required."
        case .colorInvalid: return "Color must look like #RRGGBB."
        }
    }
}

/// Single source of truth for input rules; used by the server (authoritative) and the app (instant feedback).
public enum ValidationRules {
    public static let minPasswordLength = 8
    /// bcrypt only uses the first 72 bytes.
    public static let maxPasswordBytes = 72
    public static let maxTitleLength = 100
    public static let maxNotesLength = 500
    public static let maxCategoryNameLength = 30
    public static let maxAmount: Int64 = 100_000_000_000
    /// Future-dated expenses are allowed (planned spending) but only up to a year ahead.
    public static let maxFutureDays = 365
    public static let earliestDate = Date(timeIntervalSince1970: 946_684_800) // 2000-01-01

    public static func normalizedEmail(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    public static func validateEmail(_ raw: String) -> [ValidationIssue] {
        let pattern = #"^[A-Z0-9a-z._%+\-]+@[A-Za-z0-9\-]+(\.[A-Za-z0-9\-]+)*\.[A-Za-z]{2,}$"#
        let email = normalizedEmail(raw)
        return email.range(of: pattern, options: .regularExpression) == nil ? [.emailInvalid] : []
    }

    public static func validatePassword(_ password: String) -> [ValidationIssue] {
        if password.count < minPasswordLength { return [.passwordTooShort(min: minPasswordLength)] }
        if password.utf8.count > maxPasswordBytes { return [.passwordTooLong(max: maxPasswordBytes)] }
        return []
    }

    public static func validateExpense(title: String, amount: Int64, date: Date, notes: String?,
                                       location: LocationDTO?, now: Date = Date()) -> [ValidationIssue] {
        var issues: [ValidationIssue] = []
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedTitle.isEmpty { issues.append(.titleEmpty) }
        else if trimmedTitle.count > maxTitleLength { issues.append(.titleTooLong(max: maxTitleLength)) }

        if amount <= 0 { issues.append(.amountNotPositive) }
        else if amount > maxAmount { issues.append(.amountTooLarge(max: maxAmount)) }

        let latest = now.addingTimeInterval(TimeInterval(maxFutureDays * 86_400))
        if date < earliestDate || date > latest { issues.append(.dateOutOfRange) }

        if let notes, notes.count > maxNotesLength { issues.append(.notesTooLong(max: maxNotesLength)) }

        if let location {
            let validName = !location.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            let validCoords = (-90...90).contains(location.latitude) && (-180...180).contains(location.longitude)
            if !validName || !validCoords { issues.append(.locationInvalid) }
        }
        return issues
    }

    public static func validateCategory(name: String, icon: String, colorHex: String) -> [ValidationIssue] {
        var issues: [ValidationIssue] = []
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { issues.append(.categoryNameEmpty) }
        else if trimmed.count > maxCategoryNameLength { issues.append(.categoryNameTooLong(max: maxCategoryNameLength)) }
        if icon.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { issues.append(.categoryIconEmpty) }
        if colorHex.range(of: #"^#[0-9A-Fa-f]{6}$"#, options: .regularExpression) == nil { issues.append(.colorInvalid) }
        return issues
    }
}

public extension RegisterRequest {
    func validationIssues() -> [ValidationIssue] {
        ValidationRules.validateEmail(email) + ValidationRules.validatePassword(password)
    }
}

public extension LoginRequest {
    /// Login only checks presence/shape; password strength rules apply at registration.
    func validationIssues() -> [ValidationIssue] {
        ValidationRules.validateEmail(email) + (password.isEmpty ? [.passwordTooShort(min: 1)] : [])
    }
}

public extension UpsertExpenseRequest {
    func validationIssues(now: Date = Date()) -> [ValidationIssue] {
        ValidationRules.validateExpense(title: title, amount: amount, date: date, notes: notes, location: location, now: now)
    }
}

public extension UpsertCategoryRequest {
    func validationIssues() -> [ValidationIssue] {
        ValidationRules.validateCategory(name: name, icon: icon, colorHex: colorHex)
    }
}

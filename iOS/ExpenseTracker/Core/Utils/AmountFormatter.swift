import Foundation

/// Parsing/formatting of VND amounts typed by the user. Locale independent:
/// "1.250.000", "1,250,000" and "1 250 000 ₫" all mean 1250000.
enum AmountFormatter {
    static func digits(_ text: String) -> String {
        text.filter { ("0"..."9").contains($0) }
    }

    /// `nil` for empty input or numbers that cannot fit an `Int64`.
    static func parse(_ text: String) -> Int64? {
        let d = digits(text)
        guard !d.isEmpty, d.count <= 18 else { return nil }
        return Int64(d)
    }

    /// "1250000" → "1.250.000" (leading zeros dropped).
    static func grouped(_ digits: String) -> String {
        guard !digits.isEmpty else { return "" }
        let trimmed = String(digits.drop(while: { $0 == "0" }))
        let source = trimmed.isEmpty ? "0" : trimmed
        var result = ""
        for (index, character) in source.reversed().enumerated() {
            if index > 0 && index % 3 == 0 { result.append(".") }
            result.append(character)
        }
        return String(result.reversed())
    }

    /// Re-formats whatever the user typed/pasted while keeping only the digits.
    static func reformat(_ text: String) -> String {
        grouped(digits(text))
    }

    static func text(for amount: Int64) -> String {
        grouped(String(amount))
    }
}

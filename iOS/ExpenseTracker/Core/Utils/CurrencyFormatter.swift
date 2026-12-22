import Foundation

enum CurrencyFormatter {
    private static let formatter: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .currency
        f.locale = Locale(identifier: "vi_VN")
        f.currencyCode = "VND"
        f.maximumFractionDigits = 0
        return f
    }()

    /// `1250000` → `1.250.000 ₫`
    static func string(from amount: Int64) -> String {
        formatter.string(from: NSNumber(value: amount)) ?? "\(amount) ₫"
    }
}

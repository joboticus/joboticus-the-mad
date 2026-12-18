import Foundation

enum Money {
    static let commonCurrencies = ["USD", "EUR", "GBP", "CAD", "AUD", "MXN", "JPY", "INR", "CHF", "SGD"]

    static var deviceCurrency: String { Locale.current.currency?.identifier ?? "USD" }

    private static func makeFormatter(_ code: String) -> NumberFormatter {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = code
        return formatter
    }

    /// 2 for dollars, 0 for yen.
    static func fractionDigits(_ code: String) -> Int {
        makeFormatter(code).maximumFractionDigits
    }

    static func format(_ cents: Int, _ code: String) -> String {
        let formatter = makeFormatter(code)
        let value = Decimal(sign: cents < 0 ? .minus : .plus,
                            exponent: -formatter.maximumFractionDigits,
                            significand: Decimal(abs(cents)))
        return formatter.string(from: value as NSDecimalNumber) ?? "\(value)"
    }

    /// Plain text for an amount field, such as "12.50".
    static func editingText(_ cents: Int, digits: Int, separator: String) -> String {
        guard digits > 0 else { return String(cents) }
        var scale = 1
        for _ in 0..<digits { scale *= 10 }
        let fraction = String(cents % scale)
        let padding = String(repeating: "0", count: digits - fraction.count)
        return "\(cents / scale)\(separator)\(padding)\(fraction)"
    }

    /// Reads what was typed. Returns nil for anything that isn't a clean amount.
    static func parse(_ text: String, digits: Int, separator: String) -> Int? {
        let grouping = separator == "," ? "." : ","
        // "1,200" is fine, but "12,50" is refused rather than read as 1250.
        let groups = text.components(separatedBy: separator)[0].components(separatedBy: grouping)
        guard groups.dropFirst().allSatisfy({ $0.count == 3 }) else { return nil }

        let cleaned = text
            .replacingOccurrences(of: grouping, with: "")
            .trimmingCharacters(in: .whitespaces)
        guard !cleaned.isEmpty else { return nil }

        let parts = cleaned.components(separatedBy: separator)
        guard parts.count <= 2 else { return nil }
        let whole = parts[0]
        let fraction = parts.count == 2 ? parts[1] : ""
        guard whole.count <= 9, fraction.count <= digits, !(whole + fraction).isEmpty else { return nil }

        let allDigits = whole + fraction + String(repeating: "0", count: digits - fraction.count)
        guard allDigits.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
        return Int(allDigits)
    }

    static func editingText(_ cents: Int, _ code: String) -> String {
        editingText(cents, digits: fractionDigits(code), separator: Locale.current.decimalSeparator ?? ".")
    }

    static func parse(_ text: String, _ code: String) -> Int? {
        parse(text, digits: fractionDigits(code), separator: Locale.current.decimalSeparator ?? ".")
    }
}

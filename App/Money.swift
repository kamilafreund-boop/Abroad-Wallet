import Foundation

/// Formats money in the city's local currency, or in the home currency when the user has
/// flipped the toggle. Conversions use approximate reference rates (or the user's own
/// rate) and are always labelled as approximate.
struct MoneyFormat {
    let local: String
    let home: String
    let showHome: Bool
    let rate: Double // home units per local unit

    func convert(_ local: Double) -> Double { showHome ? local * rate : local }
    var code: String { showHome ? home : local }

    func callAsFunction(_ amount: Double, exact: Bool = false) -> String {
        Self.string(convert(amount), code: code, exact: exact)
    }

    /// Always in the local currency, regardless of the toggle.
    func localString(_ amount: Double, exact: Bool = false) -> String {
        Self.string(amount, code: local, exact: exact)
    }

    func homeString(_ amount: Double) -> String {
        Self.string(amount * rate, code: home, exact: false)
    }

    static func string(_ value: Double, code: String, exact: Bool = false) -> String {
        let f = NumberFormatter()
        f.numberStyle = .currency
        f.currencyCode = code
        f.locale = locale(for: code)
        // en_GB writes "THB 350"; Thai prices read "฿350", which matches the "฿฿" price level
        if code == "THB" { f.currencySymbol = "฿" }
        let big = abs(value) >= 1000 || zeroDecimal.contains(code)
        let hasCents = abs(value - value.rounded()) > 0.004
        if exact && hasCents && !zeroDecimal.contains(code) {
            f.minimumFractionDigits = 2
            f.maximumFractionDigits = 2
        } else if big || !hasCents {
            f.maximumFractionDigits = 0
            f.minimumFractionDigits = 0
        } else {
            f.minimumFractionDigits = 2
            f.maximumFractionDigits = 2
        }
        if zeroDecimal.contains(code) && abs(value) >= 10000 {
            f.maximumFractionDigits = 0
        }
        return f.string(from: NSNumber(value: value)) ?? "\(code) \(Int(value))"
    }

    static let zeroDecimal: Set<String> = ["JPY", "KRW", "IDR", "HUF", "ISK", "ALL"]

    private static func locale(for code: String) -> Locale {
        switch code {
        case "EUR": return Locale(identifier: "en_IE")
        case "GBP": return Locale(identifier: "en_GB")
        // "$" means US dollars: other dollars say whose ("A$24"), so a Sydney price never reads like
        // the "≈ $16" home-currency hint beside it. Yen is "¥2,600", not "JP¥2,600".
        case "USD", "JPY": return Locale(identifier: "en_US")
        default: return Locale(identifier: "en_GB")
        }
    }

    /// The currency's own one-character sign, when it has one that can't be mistaken for another.
    static func sign(_ code: String) -> String? {
        switch code {
        case "EUR": return "€"
        case "GBP": return "£"
        case "JPY", "CNY": return "¥"
        case "KRW": return "₩"
        case "INR": return "₹"
        case "ILS": return "₪"
        case "THB": return "฿"
        case "USD", "AUD", "NZD", "CAD": return "$"
        default: return nil
        }
    }

    /// The sign, or the code ("CZK") for currencies without a one-character sign.
    static func symbol(_ code: String) -> String {
        switch code {
        case "AUD": return "A$"
        case "NZD": return "NZ$"
        case "CAD": return "CA$"
        default: return sign(code) ?? code
        }
    }

    static let tierWords = ["cheap", "mid-range", "pricey", "splurge"]

    /// Price levels: "€€" where the currency has a one-character sign, otherwise a word
    /// ("mid-range"), so a Prague bar is never marked "$$" next to prices in crowns.
    static func tier(_ level: Int, code: String) -> String {
        guard level > 0 else { return "Free" }
        guard let s = sign(code) else { return tierWords[min(4, level) - 1] }
        // word joiners keep "€€" together so a wrapping line never splits it
        return Array(repeating: s, count: min(4, level)).joined(separator: "\u{2060}")
    }

    /// The same, capitalised for the start of a label or a chip: "Mid-range".
    static func tierTitle(_ level: Int, code: String) -> String {
        let t = tier(level, code: code)
        return t.prefix(1).uppercased() + t.dropFirst()
    }
}

enum FX {
    static let homeCurrencies = ["USD", "CAD", "GBP", "EUR", "AUD", "NZD", "CHF", "JPY", "CNY", "KRW", "SGD", "HKD", "INR", "MXN", "BRL", "SEK", "NOK", "DKK", "ZAR"]

    /// Home-currency units per one unit of local currency, from the bundled reference rates.
    static func referenceRate(local: String, home: String, perEur: [String: Double]) -> Double {
        guard let l = perEur[local], let h = perEur[home], l > 0 else { return 1 }
        return h / l
    }
}

/// Parses user-typed amounts in either "12.50" or "12,50" form.
func parseAmount(_ text: String) -> Double? {
    let cleaned = text.trimmingCharacters(in: .whitespaces)
        .replacingOccurrences(of: " ", with: "")
    guard !cleaned.isEmpty else { return nil }
    var s = cleaned
    if s.contains(",") && !s.contains(".") {
        let parts = s.split(separator: ",")
        if parts.count == 2 && parts[1].count <= 2 { s = s.replacingOccurrences(of: ",", with: ".") }
        else { s = s.replacingOccurrences(of: ",", with: "") }
    } else {
        s = s.replacingOccurrences(of: ",", with: "")
    }
    return Double(s.filter { "0123456789.".contains($0) })
}

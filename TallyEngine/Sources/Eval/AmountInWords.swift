import Foundation

/// An amount as a Vietnamese receipt writes it out: `1250000 bằng chữ` is `một triệu hai trăm năm mươi nghìn đồng`.
public struct AmountInWords: Equatable, Sendable {
    /// Lower case, on one line.
    public let text: String
    /// What the words say, with the type and currency of the line's value: rounded to whole dong or to cents.
    public let amount: Value
    /// The line's value has more decimals than the words.
    public let isRounded: Bool
    /// The line's value, exactly.
    public let original: Value
    /// How many decimals the words read: 2 for cents, otherwise 0.
    private let decimals: Int

    /// Why a line that ends in `bằng chữ` has no words. It still shows its value.
    struct Unreadable: Error {
        let reason: String
    }

    /// One more than the largest amount that is read: 999 triệu tỷ and the groups below it.
    private static let limit = Decimal(sign: .plus, exponent: 18, significand: 1)

    /// A plain number is an amount of dong.
    init(_ value: Value) throws {
        let code: String
        switch value {
        case .number: code = "VND"
        case .money(_, let currency): code = currency
        default: throw Unreadable(reason: "Only a number or an amount of money can be written in words.")
        }

        let exact = value.amount.magnitude
        let decimals = Self.decimals(of: code)
        var unrounded = exact
        var rounded = Decimal()
        NSDecimalRound(&rounded, &unrounded, decimals ?? 0, .plain)
        guard decimals != nil || rounded == exact else {
            throw Unreadable(reason: "Only whole amounts of \(code) can be written in words.")
        }
        var whole = Decimal()
        NSDecimalRound(&whole, &rounded, 0, .down)
        let cents = decimals == 2 ? (rounded - whole) * 100 : 0
        guard rounded < Self.limit, let units = Self.integer(whole), let hundredths = Self.integer(cents) else {
            throw Unreadable(reason: "Only amounts below a billion billion (10¹⁸) can be written in words.")
        }

        let isNegative = value.amount < 0 && rounded != 0
        var words = (isNegative ? ["âm"] : []) + Self.words(for: units) + [Self.name(of: code)]
        if hundredths > 0 { words += Self.words(for: hundredths) + ["xu"] }
        text = words.joined(separator: " ")
        amount = value.withAmount(isNegative ? -rounded : rounded)
        isRounded = rounded != exact
        original = value
        self.decimals = decimals ?? 0
    }

    /// For the hover: the amount the words say, in full whatever the display precision, and when it was rounded,
    /// the line's value with enough digits to see which way.
    public func explanation(locale: Locale) -> String {
        let cents = amount.amount != Self.rounded(amount.amount, 0, .plain)
        let shown = Self.format(amount, amount.amount, digits: decimals > 0 && cents ? decimals : 0, locale: locale, isExact: true)
        guard isRounded else { return shown }
        // Cut toward zero, never rounded, so the digits shown stay on the same side of a half as the value.
        // `.down` goes toward negative infinity, so the magnitude is cut and the sign put back.
        let digits = decimals + Self.extraDigits
        let magnitude = Self.rounded(original.amount.magnitude, digits, .down)
        let cut = original.amount < 0 ? -magnitude : magnitude
        let from = Self.format(original, cut, digits: digits, locale: locale, isCut: cut != original.amount)
        return "\(shown)\nRounded from \(from)."
    }

    /// Digits of the line's value shown on hover past those the words read.
    private static let extraDigits = 6

    private static func format(_ value: Value, _ amount: Decimal, digits: Int, locale: Locale, isExact: Bool = false, isCut: Bool = false) -> String {
        // The words' amount shows all its cents; the line's value, only the digits it has.
        let shown: NumberFormatStyleConfiguration.Precision = isExact ? .fractionLength(digits) : .fractionLength(0...digits)
        let number = Decimal.FormatStyle(locale: locale).precision(shown).format(amount) + (isCut ? "…" : "")
        guard case .money(_, let code) = value else { return number }
        return "\(number) \(TallyFormatter.currencySymbol(for: code))"
    }

    private static func rounded(_ amount: Decimal, _ digits: Int, _ mode: NSDecimalNumber.RoundingMode) -> Decimal {
        var amount = amount
        var result = Decimal()
        NSDecimalRound(&result, &amount, digits, mode)
        return result
    }

    // MARK: Currencies

    private static func name(of code: String) -> String {
        switch code {
        case "VND": "đồng"
        case "USD": "đô la Mỹ"
        case "EUR": "euro"
        default: code
        }
    }

    private static let currenciesWithoutCents: Set<String> = [
        "BIF", "CLP", "DJF", "GNF", "ISK", "JPY", "KMF", "KRW", "PYG", "RWF", "UGX", "UYI", "VND", "VUV", "XAF", "XOF", "XPF",
    ]
    /// Currencies with three or four decimals, whose smallest unit is not a hundredth.
    private static let currenciesWithSmallerUnits: Set<String> = ["BHD", "CLF", "IQD", "JOD", "KWD", "LYD", "OMR", "TND", "UYW"]

    /// How many decimals the words read, or nil when only whole amounts have words, as for coins and gold.
    private static func decimals(of code: String) -> Int? {
        if currenciesWithoutCents.contains(code) { return 0 }
        if CoinCatalog.isCoin(code) || currenciesWithSmallerUnits.contains(code) { return nil }
        // XAU, XDR and the like are not divided into cents; these two are ordinary currencies.
        if code.hasPrefix("X"), !["XCD", "XCG"].contains(code) { return nil }
        return 2
    }

    // MARK: Reading

    private static let digits = ["không", "một", "hai", "ba", "bốn", "năm", "sáu", "bảy", "tám", "chín"]

    private static func integer(_ amount: Decimal) -> Int? { Int(NSDecimalNumber(decimal: amount).stringValue) }

    static func words(for number: Int) -> [String] {
        number == 0 ? [digits[0]] : words(for: number, isLeading: true)
    }

    /// `number` is positive. After a higher group (not `isLeading`), hundreds are said even when there are none.
    private static func words(for number: Int, isLeading: Bool) -> [String] {
        for (size, name) in [(1_000_000_000, "tỷ"), (1_000_000, "triệu"), (1_000, "nghìn")] where number >= size {
            // What counts the billions is read like any number, as in `một nghìn năm trăm tỷ`.
            let rest = number % size
            return words(for: number / size, isLeading: isLeading) + [name] + (rest == 0 ? [] : words(for: rest, isLeading: false))
        }
        let (hundreds, tens, ones) = (number / 100, number / 10 % 10, number % 10)
        var words: [String] = []
        if hundreds > 0 || !isLeading { words += [digits[hundreds], "trăm"] }
        switch tens {
        case 0: if ones > 0, !words.isEmpty { words.append("linh") }
        case 1: words.append("mười")
        default: words += [digits[tens], "mươi"]
        }
        switch ones {
        case 0: break
        case 1 where tens > 1: words.append("mốt")
        case 5 where tens > 0: words.append("lăm")
        default: words.append(digits[ones])
        }
        return words
    }
}

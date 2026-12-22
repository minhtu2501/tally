import Foundation

public struct TallyFormatter: ValueFormatting {
    /// Money never shows more than cents, whatever the currency.
    static let moneyFractionDigits = 2
    /// Numbers of magnitude one or more show at most this many decimals.
    static let numberFractionDigits = 2
    /// Numbers below one keep this many significant digits, as in 0.000123.
    static let smallNumberSignificantDigits = 3

    /// Coin amounts show up to satoshis, whatever the precision setting.
    static let coinFractionDigits = 8

    private let precision: Int

    /// `precision` is the user's maximum number of decimal places. Display trims further:
    /// money to cents, other numbers to two decimals, and small numbers to three significant digits.
    public init(precision: Int) {
        self.precision = max(0, precision)
    }

    /// Fiat amounts below one that come from a market price keep three significant digits, because cents
    /// would show a cheap coin's price as 0. Everything else follows the usual rules.
    public func format(_ value: Value, locale: Locale, isMarketDerived: Bool) -> String {
        switch value {
        case .number(let amount):
            return number(locale, digits: fractionDigits(for: amount)).format(amount)
        case .percentage(let fraction):
            return Decimal.FormatStyle.Percent(locale: locale)
                .precision(.fractionLength(0...fractionDigits(for: fraction * 100)))
                .rounded(rule: .toNearestOrAwayFromZero)
                .format(fraction)
        case .quantity(let amount, let unit):
            return "\(number(locale, digits: fractionDigits(for: amount)).format(amount)) \(unit.symbol)"
        case .money(let amount, let code):
            let digits = moneyFractionDigits(for: amount, code: code, isMarketDerived: isMarketDerived)
            return "\(number(locale, digits: digits).format(amount)) \(Self.currencySymbol(for: code))"
        case .date(let date):
            let formatter = DateFormatter()
            formatter.locale = locale
            formatter.timeZone = date.timeZone
            formatter.dateStyle = .medium
            formatter.timeStyle = .long
            return formatter.string(from: date.instant)
        }
    }

    public func fractionDigits(for value: Value, isMarketDerived: Bool) -> Int? {
        switch value {
        case .number(let amount), .quantity(let amount, _): fractionDigits(for: amount)
        // A percentage shows its fraction times 100.
        case .percentage(let fraction): fractionDigits(for: fraction * 100) + 2
        case .money(let amount, let code): moneyFractionDigits(for: amount, code: code, isMarketDerived: isMarketDerived)
        case .date: nil
        }
    }

    private func moneyFractionDigits(for amount: Decimal, code: String, isMarketDerived: Bool) -> Int {
        if CoinCatalog.isCoin(code) {
            Self.coinFractionDigits(for: amount)
        } else if isMarketDerived, amount.magnitude < 1, amount != 0 {
            Self.significantFractionDigits(for: amount)
        } else {
            min(precision, Self.moneyFractionDigits)
        }
    }

    private static func coinFractionDigits(for amount: Decimal) -> Int {
        // Half of the last place still rounds up to a visible digit; anything smaller needs more places.
        let smallestVisible = Decimal(sign: .plus, exponent: -coinFractionDigits - 1, significand: 5)
        return amount == 0 || amount.magnitude >= smallestVisible
            ? coinFractionDigits : significantFractionDigits(for: amount)
    }

    private static func significantFractionDigits(for amount: Decimal) -> Int {
        var digits = smallNumberSignificantDigits
        var scaled = amount.magnitude * 10
        while scaled < 1, scaled > 0 {
            digits += 1
            scaled *= 10
        }
        return digits
    }

    /// Vietnamese dong shows its sign, `1.311.350 ₫`. Other currencies keep their ISO code, because
    /// symbols such as `$` are shared by several currencies and their placement varies by locale.
    static func currencySymbol(for code: String) -> String {
        code == "VND" ? "₫" : code
    }

    private func number(_ locale: Locale, digits: Int) -> Decimal.FormatStyle {
        Decimal.FormatStyle(locale: locale)
            .precision(.fractionLength(0...digits))
            .rounded(rule: .toNearestOrAwayFromZero)
    }

    func fractionDigits(for amount: Decimal) -> Int {
        let magnitude = amount.magnitude
        guard magnitude < 1, magnitude > 0 else { return min(precision, Self.numberFractionDigits) }
        // Count the zeros between the decimal point and the first significant digit.
        var zeros = 0
        var scaled = magnitude * 10
        while scaled < 1, zeros < precision {
            zeros += 1
            scaled *= 10
        }
        return min(precision, max(Self.numberFractionDigits, zeros + Self.smallNumberSignificantDigits))
    }
}

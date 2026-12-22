import Foundation

public enum UnitDimension: Equatable, Sendable {
    case length, mass, volume, temperature, time, data
}

/// Canonical identity returned by the unit provider after resolving an input symbol.
public struct Unit: Equatable, Sendable {
    public let symbol: String
    public let dimension: UnitDimension

    public init(symbol: String, dimension: UnitDimension) {
        self.symbol = symbol
        self.dimension = dimension
    }
}

public struct ZonedDate: Equatable, Sendable {
    public let instant: Date
    public let timeZone: TimeZone

    public init(instant: Date, timeZone: TimeZone) {
        self.instant = instant
        self.timeZone = timeZone
    }
}

public enum Value: Equatable, Sendable {
    case number(Decimal)
    /// A fractional ratio. For example, 15% is represented by 0.15.
    case percentage(Decimal)
    case quantity(Decimal, unit: Unit)
    case money(Decimal, currencyCode: String)
    case date(ZonedDate)
}

public protocol ValueFormatting: Sendable {
    /// `isMarketDerived` comes from the line's result; see `LineResult.isMarketDerived`.
    func format(_ value: Value, locale: Locale, isMarketDerived: Bool) -> String
    /// How many decimal places `format` rounds this value to, or nil when it isn't known.
    func fractionDigits(for value: Value, isMarketDerived: Bool) -> Int?
    /// The locale `format` writes numbers with when asked for `locale`, as when the app's Number Format
    /// differs from the interface language.
    func numberLocale(for locale: Locale) -> Locale
}

public extension ValueFormatting {
    func fractionDigits(for value: Value, isMarketDerived: Bool) -> Int? { nil }

    func numberLocale(for locale: Locale) -> Locale { locale }

    func format(_ value: Value, locale: Locale) -> String {
        format(value, locale: locale, isMarketDerived: false)
    }
}

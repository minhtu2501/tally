import Foundation

public struct LineResult: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case value(Value)
        case blank, comment, header
        case error(Diagnostic)
    }

    public let line: SourceLine
    public let kind: Kind
    public let tokens: [Token]

    public init(line: SourceLine, kind: Kind, tokens: [Token] = []) {
        self.line = line
        self.kind = kind
        self.tokens = tokens
    }
}

public protocol Evaluator: Sendable {
    /// Returns one result per physical line, in order, even when individual lines fail.
    /// Implementations can throw to cancel the document pass.
    func evaluate(_ document: String, context: EvaluationContext) throws -> [LineResult]
}

public protocol UnitProviding: Sendable {
    func unit(for symbol: String) -> Unit?
    func convert(_ amount: Decimal, from source: Unit, to destination: Unit) throws -> Decimal
}

public struct ExchangeRate: Equatable, Sendable {
    public enum Source: Equatable, Sendable {
        case refreshed, cache, fallback
    }

    /// Destination currency units per source currency unit.
    public let multiplier: Decimal
    public let asOf: Date
    public let source: Source

    public init(multiplier: Decimal, asOf: Date, source: Source) {
        self.multiplier = multiplier
        self.asOf = asOf
        self.source = source
    }
}

/// Supplies rates from a locally available snapshot. Refresh and persistence stay outside evaluation.
public protocol ExchangeRateProviding: Sendable {
    func rate(from sourceCurrencyCode: String, to destinationCurrencyCode: String) -> ExchangeRate?
}

public protocol EvaluationClock: Sendable {
    var now: Date { get }
}

public protocol TimeZoneProviding: Sendable {
    var defaultTimeZone: TimeZone { get }
    func timeZone(for identifier: String) -> TimeZone?
}

public protocol DateEvaluating: Sendable {
    func resolve(_ expression: DateExpression, now: Date, timeZones: any TimeZoneProviding) throws -> ZonedDate
    func adding(_ amount: Decimal, unit: Unit, to date: ZonedDate, units: any UnitProviding) throws -> ZonedDate
    /// Signed elapsed seconds between two absolute instants.
    func seconds(from start: ZonedDate, to end: ZonedDate) -> Decimal
}

public struct EvaluationContext: Sendable {
    public let units: any UnitProviding
    public let exchangeRates: any ExchangeRateProviding
    public let dates: any DateEvaluating
    public let clock: any EvaluationClock
    public let timeZones: any TimeZoneProviding

    public init(
        units: any UnitProviding,
        exchangeRates: any ExchangeRateProviding,
        dates: any DateEvaluating,
        clock: any EvaluationClock,
        timeZones: any TimeZoneProviding
    ) {
        self.units = units
        self.exchangeRates = exchangeRates
        self.dates = dates
        self.clock = clock
        self.timeZones = timeZones
    }
}

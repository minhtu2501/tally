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
    /// Why a line that isn't wrong has nothing to show, as in `#an total` with no tagged lines.
    public let emptyReason: String?
    /// References to other lines, without words that are the user's variables.
    public let references: [LineReference]
    /// The tickers written on this line and what is known about them, with or without a result.
    public let stocks: [StockLookup]
    /// The gold priced on this line and what is known about it, with or without a result.
    public let gold: [GoldLookup]
    /// The value was worked out from a coin, stock or gold price, so a fiat amount may be a tiny price worth showing in full.
    public let isMarketDerived: Bool
    /// For a settle-up line such as `chia đều #an #minh`: the transfers it shows. Its value is one share.
    public let settlement: Settlement?
    /// For a lunar phrase: the lunar date it shows, and its hover. Its value stays the solar date.
    public let lunar: LunarResult?
    /// For a line that ends in `bằng chữ`: the words it shows. Its value stays the number.
    public let words: AmountInWords?
    /// For a line that ends in `bằng chữ` whose value has no words, such as `5 kg bằng chữ`: why. It shows its value.
    public let wordsUnavailable: String?
    /// The line adds up other lines, as `total`, `avg`, `#an total` and settle-up lines do, so it never
    /// counts toward another total.
    public let isAggregate: Bool
    /// The line is a settle-up line, with or without a result.
    public let isSettleUp: Bool
    /// For a line that is a salary phrase such as `lương gross 30tr`: how its value was worked out.
    public let salary: SalaryBreakdown?
    /// The exchange rates looked up for this line, in order, with or without a result. A line that only
    /// calculates with another line's value lists none.
    public let rates: [RateLookup]

    public init(line: SourceLine, kind: Kind, tokens: [Token] = [], emptyReason: String? = nil,
                references: [LineReference] = [], isMarketDerived: Bool = false,
                stocks: [StockLookup] = [], gold: [GoldLookup] = [], settlement: Settlement? = nil,
                lunar: LunarResult? = nil, words: AmountInWords? = nil, wordsUnavailable: String? = nil,
                isAggregate: Bool = false, isSettleUp: Bool = false, salary: SalaryBreakdown? = nil,
                rates: [RateLookup] = []) {
        self.line = line
        self.kind = kind
        self.tokens = tokens
        self.emptyReason = emptyReason
        self.references = references
        self.isMarketDerived = isMarketDerived
        self.stocks = stocks
        self.gold = gold
        self.settlement = settlement
        self.lunar = lunar
        self.words = words
        self.wordsUnavailable = wordsUnavailable
        self.isAggregate = isAggregate
        self.isSettleUp = isSettleUp
        self.salary = salary
        self.rates = rates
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

/// A rate that a line's calculation asked for, and the answer.
public struct RateLookup: Equatable, Sendable {
    public let source: String
    public let destination: String
    /// Nil when there is no rate for the pair, so its line has no result.
    public let rate: ExchangeRate?

    public init(source: String, destination: String, rate: ExchangeRate?) {
        self.source = source
        self.destination = destination
        self.rate = rate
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
    public let stocks: any StockPriceProviding
    public let gold: any GoldPriceProviding

    public init(
        units: any UnitProviding,
        exchangeRates: any ExchangeRateProviding,
        dates: any DateEvaluating,
        clock: any EvaluationClock,
        timeZones: any TimeZoneProviding,
        stocks: any StockPriceProviding = StockSnapshot(),
        gold: any GoldPriceProviding = GoldSnapshot()
    ) {
        self.units = units
        self.exchangeRates = exchangeRates
        self.dates = dates
        self.clock = clock
        self.timeZones = timeZones
        self.stocks = stocks
        self.gold = gold
    }
}

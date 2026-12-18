import Foundation

/// An immutable, local provider that can be reused across an entire document pass.
public struct ExchangeRateSnapshot: ExchangeRateProviding {
    private let table: USDRateTable?
    private let source: ExchangeRate.Source
    private var coinPrices: [String: CoinPrice] = [:]

    init(table: USDRateTable?, source: ExchangeRate.Source) {
        self.table = table
        self.source = source
    }

    /// Adds coin prices, which compete with the daily table's on their timestamps.
    public func with(coinPrices: [String: CoinPrice]) -> ExchangeRateSnapshot {
        var copy = self
        copy.coinPrices = coinPrices
        return copy
    }

    public func rate(from sourceCurrencyCode: String, to destinationCurrencyCode: String) -> ExchangeRate? {
        let from = sourceCurrencyCode.uppercased()
        let to = destinationCurrencyCode.uppercased()
        if CoinCatalog.isCoin(from) || CoinCatalog.isCoin(to) { return coinRate(from: from, to: to) }
        return table?.rate(from: from, to: to, source: source)
            ?? USDRateTable.fallback.rate(from: from, to: to, source: .fallback)
    }

    /// When the prices of the given coins were updated, judged by the oldest one in use.
    public func coinStatus(for coins: Set<String>, now: Date = .now) -> CoinPriceStatus {
        let values = coins.sorted().map { ($0, coinValue($0)) }
        let updated = values.compactMap { $0.1?.asOf }.min()
        return CoinPriceStatus(
            updated: updated,
            isStale: updated.map { now.timeIntervalSince($0) > CoinPriceStatus.staleAfter } ?? false,
            usesCoinGecko: values.contains { $0.1?.isLive == true },
            missing: values.filter { $0.1 == nil }.map(\.0)
        )
    }

    /// US dollars per unit, kept as a fraction so that only the final division rounds.
    private struct DollarValue {
        let numerator: Decimal
        let denominator: Decimal
        /// Nil for the dollar itself, which is never out of date.
        let asOf: Date?
        let source: ExchangeRate.Source
        var isLive = false
    }

    private func coinRate(from: String, to: String) -> ExchangeRate? {
        guard let base = value(of: from), let target = value(of: to) else { return nil }
        let multiplier = DecimalArithmetic.divide(
            DecimalArithmetic.multiply(base.numerator, target.denominator),
            DecimalArithmetic.multiply(base.denominator, target.numerator)
        )
        guard multiplier.isFinite, multiplier > 0,
              let oldest = [base, target].filter({ $0.asOf != nil }).min(by: { $0.asOf! < $1.asOf! }),
              let asOf = oldest.asOf else { return nil }
        return ExchangeRate(multiplier: multiplier, asOf: asOf, source: oldest.source)
    }

    private func value(of code: String) -> DollarValue? {
        if CoinCatalog.isCoin(code) { return coinValue(code) }
        if code == "USD" { return DollarValue(numerator: 1, denominator: 1, asOf: nil, source: source) }
        if let table, let quote = table.quotes[code] {
            return DollarValue(numerator: 1, denominator: quote, asOf: table.asOf, source: source)
        }
        return USDRateTable.fallback.quotes[code].map {
            DollarValue(numerator: 1, denominator: $0, asOf: USDRateTable.fallback.asOf, source: .fallback)
        }
    }

    /// The newer of the two sources wins.
    private func coinValue(_ symbol: String) -> DollarValue? {
        let live = coinPrices[symbol].map {
            DollarValue(numerator: $0.usd, denominator: 1, asOf: $0.asOf, source: .cache, isLive: true)
        }
        guard let table, let quote = table.coinQuotes[symbol] else { return live }
        if let live, let asOf = live.asOf, asOf >= table.asOf { return live }
        return DollarValue(numerator: 1, denominator: quote, asOf: table.asOf, source: source)
    }
}

/// What the rate status says about the coins a note uses.
public struct CoinPriceStatus: Equatable, Sendable {
    /// Prices refresh every few minutes while a note uses a coin, so an hour means refreshing fails.
    static let staleAfter: TimeInterval = 60 * 60

    /// The oldest price in use, or nil when no coin has a price.
    public let updated: Date?
    public let isStale: Bool
    /// CoinGecko asks to be credited wherever its prices are shown.
    public let usesCoinGecko: Bool
    /// Coins without any known price.
    public let missing: [String]
}

struct USDRateTable: Sendable {
    let asOf: Date
    let quotes: [String: Decimal]
    /// Coin units per US dollar. Only the downloaded table has coins; none are bundled.
    var coinQuotes: [String: Decimal] = [:]

    // Rounded quotes from the upstream USD table published on 2025-01-01.
    static let fallback = USDRateTable(asOf: Date(timeIntervalSince1970: 1_735_689_600), quotes: [
        "USD": 1,
        "VND": 25_481,
        "EUR": Decimal(966) / 1_000,
        "GBP": Decimal(799) / 1_000,
        "JPY": Decimal(1_573) / 10,
        "CAD": Decimal(1_439) / 1_000,
        "AUD": Decimal(1_616) / 1_000,
    ])

    func rate(from: String, to: String, source: ExchangeRate.Source) -> ExchangeRate? {
        guard let base = quotes[from], let target = quotes[to] else { return nil }
        let multiplier = target / base
        guard multiplier.isFinite, multiplier > 0 else { return nil }
        return ExchangeRate(multiplier: multiplier, asOf: asOf, source: source)
    }
}

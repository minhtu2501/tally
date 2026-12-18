import Foundation

/// One listing's last trade, in the currency the source reports.
public struct StockQuote: Codable, Equatable, Sendable {
    public let price: Decimal
    public let currencyCode: String
    public let company: String
    public let exchange: String
    /// When the stock last traded at this price.
    public let asOf: Date
    /// When Tally fetched it.
    public let fetched: Date
}

/// What is known about a ticker used on a line.
public struct StockLookup: Equatable, Sendable {
    public enum Outcome: Equatable, Sendable {
        case quote(StockQuote)
        /// The source has no live listing.
        case unlisted
        /// Not looked up yet, or the lookup failed.
        case pending
    }

    public let ticker: StockTicker
    public let outcome: Outcome

    public init(ticker: StockTicker, outcome: Outcome) {
        self.ticker = ticker
        self.outcome = outcome
    }

    public var quote: StockQuote? {
        if case .quote(let quote) = outcome { return quote }
        return nil
    }

    /// Shown when the pointer rests on the result, so a wrong match or a missing price is easy to see.
    public func explanation(locale: Locale, timeZone: TimeZone = .current) -> String {
        switch outcome {
        case .quote(let quote):
            let price = quote.price.formatted(.number.precision(.fractionLength(0...4)).locale(locale))
            let time = quote.asOf.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened, locale: locale, timeZone: timeZone))
            return """
                \(ticker): \(quote.company), \(quote.exchange)
                \(price) \(quote.currencyCode) at \(time)
                \(ticker.provider == .yahoo ? "Yahoo Finance" : "\(ticker.provider.name), unofficial"), may be delayed
                """
        case .unlisted:
            return switch ticker.provider {
            case .yahoo:
                "No listing for \(ticker) with a trade in the last 30 days on Yahoo Finance."
            case .vndirect:
                "No trade in \(ticker) in the last 30 days on VNDirect. "
                    + "For a US stock with the same ticker, type $\(ticker.symbol).US."
            }
        case .pending:
            return "No price for \(ticker) yet."
        }
    }
}

/// Supplies quotes from a local snapshot. Requests stay outside evaluation.
public protocol StockPriceProviding: Sendable {
    func lookup(_ ticker: StockTicker) -> StockLookup
}

/// What the rate status says about the stocks a note uses.
public struct StockPriceStatus: Equatable, Sendable {
    static let staleAfter: TimeInterval = 60 * 60

    /// The oldest fetch in use, or nil when no ticker has a price.
    public let updated: Date?
    public let isStale: Bool
    /// Tickers without a price.
    public let missing: [String]
    /// Where the prices in use come from, or would come from when there are none.
    public let sources: [StockProvider]
}

/// Everything known about stocks, reusable across a document pass.
public struct StockSnapshot: StockPriceProviding, Equatable {
    struct Listing: Codable, Equatable, Sendable {
        var quote: StockQuote?
        /// The source answered and has no live listing.
        var isUnlisted = false
        var checked: Date
    }

    /// Listings by `key(for:in:)`.
    var listings: [String: Listing] = [:]
    /// The market chosen for each ticker typed without one. Never changes once set.
    var markets: [String: StockMarket] = [:]

    public init() {}

    /// Names the provider unless it is Yahoo, so what one provider said about a listing, such as that it
    /// does not exist, never stands for the other.
    static func key(for ticker: StockTicker, in market: StockMarket) -> String {
        let listing = "\(ticker.symbol).\(market.rawValue)"
        return ticker.provider == .yahoo ? listing : "\(listing)@\(ticker.provider.name)"
    }

    func candidates(for ticker: StockTicker) -> [StockMarket] {
        if ticker.market == nil, let remembered = markets[ticker.symbol] { return [remembered] }
        return ticker.candidateMarkets
    }

    public func lookup(_ ticker: StockTicker) -> StockLookup {
        for market in candidates(for: ticker) {
            guard let listing = listings[Self.key(for: ticker, in: market)] else {
                return StockLookup(ticker: ticker, outcome: .pending)
            }
            if let quote = listing.quote { return StockLookup(ticker: ticker, outcome: .quote(quote)) }
            if !listing.isUnlisted { return StockLookup(ticker: ticker, outcome: .pending) }
        }
        return StockLookup(ticker: ticker, outcome: .unlisted)
    }

    public func status(for tickers: Set<StockTicker>, now: Date = .now) -> StockPriceStatus {
        let lookups = tickers.map(lookup)
        let quoted = lookups.filter { $0.quote != nil }
        let updated = quoted.compactMap { $0.quote?.fetched }.min()
        let sources = Set((quoted.isEmpty ? lookups : quoted).map(\.ticker.provider))
        return StockPriceStatus(
            updated: updated,
            isStale: updated.map { now.timeIntervalSince($0) > StockPriceStatus.staleAfter } ?? false,
            missing: lookups.filter { $0.quote == nil }.map(\.ticker.description).sorted(),
            sources: StockProvider.allCases.filter(sources.contains)
        )
    }
}

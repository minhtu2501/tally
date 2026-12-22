import Foundation

/// A source of stock quotes. `StockTicker.provider` decides which one a ticker goes to.
public protocol StockQuoteSource: Sendable {
    /// Returns nil when the source answers but has no usable listing. Throws when it does not answer
    /// or refuses, which says nothing about the listing.
    func quote(for symbol: String, in market: StockMarket, now: Date) async throws -> StockQuote?
}

/// Yahoo Finance's chart endpoint. It is unofficial: there is no key, contract, or published limit.
/// Tally sends a plain request and, when refused, waits. It must never work around a refusal.
public struct YahooFinance: StockQuoteSource {
    public typealias Transport = @Sendable (URLRequest) async throws -> (Data, URLResponse)

    private let transport: Transport

    public init(transport: Transport? = nil) {
        self.transport = transport ?? { try await PriceRequest.send($0) }
    }

    public func quote(for symbol: String, in market: StockMarket, now: Date) async throws -> StockQuote? {
        // Yahoo writes Vietnamese listings as `FPT.VN`, US ones bare, and share classes as `BRK-B`.
        let symbol = market == .vietnam ? "\(symbol).VN" : symbol
        let url = URL(string: "https://query1.finance.yahoo.com/v8/finance/chart/\(symbol)?range=1d&interval=1d")!
        let (data, response) = try await PriceRequest.answer(to: PriceRequest.make(url), through: transport)
        if (response as? HTTPURLResponse)?.statusCode == 404 { return nil }
        try HTTPFailure.check(response, now: now)
        return try Self.decode(data, symbol: symbol, now: now)
    }

    static func decode(_ data: Data, symbol: String, now: Date) throws -> StockQuote? {
        let chart = try JSONDecoder().decode(Response.self, from: data).chart
        guard let meta = chart.result?.first?.meta,
              meta.symbol == symbol,
              // Retired symbols and other asset kinds answer too.
              let kind = meta.instrumentType, ["EQUITY", "ETF", "MUTUALFUND"].contains(kind),
              let price = meta.regularMarketPrice, price.isFinite, price > 0,
              // Some markets quote in hundredths, such as GBp, which is not an ISO code.
              let currency = meta.currency, currencyCodes.contains(currency),
              let time = meta.regularMarketTime, time > 0 else { return nil }
        let asOf = Date(timeIntervalSince1970: time)
        guard asOf.timeIntervalSince(now) < 24 * 60 * 60 else { return nil }
        return StockQuote(
            price: price, currencyCode: currency, company: meta.longName ?? meta.shortName ?? symbol,
            exchange: meta.fullExchangeName ?? "Unknown exchange", asOf: asOf, fetched: now
        )
    }

    private static let currencyCodes = Set(Locale.Currency.isoCurrencies.map(\.identifier))

    private struct Response: Decodable {
        struct Chart: Decodable { let result: [Result]? }
        struct Result: Decodable { let meta: Meta }
        let chart: Chart
    }

    /// A field of an unexpected type reads as missing.
    private struct Meta: Decodable {
        var symbol, currency, instrumentType, fullExchangeName, longName, shortName: String?
        var regularMarketPrice: Decimal?
        var regularMarketTime: Double?

        private enum Key: String, CodingKey {
            case symbol, currency, instrumentType, fullExchangeName, longName, shortName
            case regularMarketPrice, regularMarketTime
        }

        init(from decoder: any Decoder) throws {
            let values = try decoder.container(keyedBy: Key.self)
            func text(_ key: Key) -> String? { try? values.decode(String.self, forKey: key) }
            symbol = text(.symbol)
            currency = text(.currency)
            instrumentType = text(.instrumentType)
            fullExchangeName = text(.fullExchangeName)
            longName = text(.longName)
            shortName = text(.shortName)
            regularMarketPrice = try? values.decode(Decimal.self, forKey: .regularMarketPrice)
            regularMarketTime = try? values.decode(Double.self, forKey: .regularMarketTime)
        }
    }
}

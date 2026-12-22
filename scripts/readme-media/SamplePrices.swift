import Foundation
import TallyEngine

/// Round, invented prices, saved where the app's own services keep their last download. One timestamp
/// taken per render run stamps the daily rate table, coins, stocks, and gold so footers stay current and
/// light/dark pairs match while every figure remains fictional and fixed.
enum SamplePrices {
    static let runDate: Date = {
        if let raw = ProcessInfo.processInfo.environment["TALLY_MEDIA_TIMESTAMP"],
           let parsed = ISO8601DateFormatter().date(from: raw) {
            return parsed
        }
        return Date()
    }()

    private static var utcDay: String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .gmt
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: runDate)
    }

    private static func ratesPayload(samplePrices: Bool) -> Data {
        let usd: [String: Any] = samplePrices
            // Units per US dollar, so one BTC is 100,000 USD.
            ? ["usd": 1, "vnd": 25_000, "eur": 0.95, "btc": 0.00001]
            // Same rounded rates as the bundled table, dated today so windows without market prices stay calm.
            : ["usd": 1, "vnd": 25_481, "eur": 0.966, "gbp": 0.799, "jpy": 157.3, "cad": 1.439, "aud": 1.616]
        let rates: [String: Any] = ["date": utcDay, "usd": usd]
        return try! JSONSerialization.data(withJSONObject: rates)
    }

    static func rateService(in folder: URL, samplePrices: Bool) -> CurrencyRateService {
        let payload = ratesPayload(samplePrices: samplePrices)
        let date = runDate
        return CurrencyRateService(
            cacheURL: folder.appending(path: "exchange-rates.json"),
            now: { date },
            transport: { request in
                (payload, HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
            }
        )
    }

    static func priceSources(samplePrices: Bool) -> TallyWorkspace.PriceSources {
        let date = runDate
        var sources = TallyWorkspace.PriceSources()
        sources.now = { date }
        guard samplePrices else {
            sources.isNoteOnScreen = { false }
            return sources
        }
        let coinPayload = try! JSONSerialization.data(withJSONObject: [
            "bitcoin": ["usd": 100_000, "last_updated_at": date.timeIntervalSince1970],
        ])
        sources.coins = { request in
            (coinPayload, HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }
        sources.yahoo = SampleStockSource(date: date)
        sources.vndirect = EmptyStockSource()
        sources.gold = [SampleGoldSource(date: date)]
        sources.isNoteOnScreen = { true }
        return sources
    }

    static func save(in folder: URL) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try ratesPayload(samplePrices: true).write(to: folder.appending(path: "exchange-rates.json"))

        let date = runDate.timeIntervalSinceReferenceDate
        func listing(_ price: Int, _ currency: String, _ company: String, _ exchange: String) -> [String: Any] {
            ["checked": date, "isUnlisted": false, "quote": [
                "price": price, "currencyCode": currency, "company": company, "exchange": exchange, "asOf": date, "fetched": date,
            ] as [String: Any]]
        }
        let stocks: [String: Any] = [
            "listings": [
                "FPT.VN": listing(100_000, "VND", "FPT Corporation", "HOSE"),
                "AAPL.US": listing(200, "USD", "Apple Inc.", "NasdaqGS"),
            ],
            "markets": ["FPT": "VN", "AAPL": "US"],
        ]
        try JSONSerialization.data(withJSONObject: stocks).write(to: folder.appending(path: "stock-prices.json"))

        func gold(_ type: String, _ product: String, buy: Int, sell: Int) -> [String: Any] {
            [
                "type": type, "product": product, "buy": buy, "sell": sell,
                "source": "PNJ", "asOf": date, "timeKind": "board", "boardTime": date, "fetched": date,
            ]
        }
        let goldCache: [String: Any] = [
            "quotes": [
                "SJC": gold("SJC", "Vàng miếng SJC 999.9", buy: 131_000_000, sell: 135_000_000),
                "ring": gold("ring", "Nhẫn Trơn PNJ 999.9", buy: 126_000_000, sell: 130_000_000),
            ],
            "schedules": [String: Any](),
        ]
        try JSONSerialization.data(withJSONObject: goldCache).write(to: folder.appending(path: "gold-prices.json"))
    }
}

private struct SampleStockSource: StockQuoteSource {
    let date: Date

    func quote(for symbol: String, in market: StockMarket, now: Date) async throws -> StockQuote? {
        let timestamp = date.timeIntervalSinceReferenceDate
        let fields: [String: Any]
        switch (symbol, market) {
        case ("FPT", .vietnam):
            fields = [
                "price": 100_000, "currencyCode": "VND", "company": "FPT Corporation", "exchange": "HOSE",
                "asOf": timestamp, "fetched": timestamp,
            ]
        case ("AAPL", .unitedStates):
            fields = [
                "price": 200, "currencyCode": "USD", "company": "Apple Inc.", "exchange": "NasdaqGS",
                "asOf": timestamp, "fetched": timestamp,
            ]
        default:
            return nil
        }
        return try JSONDecoder().decode(StockQuote.self, from: JSONSerialization.data(withJSONObject: fields))
    }
}

private struct EmptyStockSource: StockQuoteSource {
    func quote(for symbol: String, in market: StockMarket, now: Date) async throws -> StockQuote? { nil }
}

private struct SampleGoldSource: GoldPriceSource {
    let date: Date
    let id = "sample-pnj"
    let types: Set<GoldType> = [.sjcBar, .ring]

    func quotes(now: Date) async throws -> [GoldQuote] {
        [
            GoldQuote(
                type: .sjcBar, product: "Vàng miếng SJC 999.9", buy: 131_000_000, sell: 135_000_000,
                source: "PNJ", asOf: date, timeKind: .board, boardTime: date, fetched: date
            ),
            GoldQuote(
                type: .ring, product: "Nhẫn Trơn PNJ 999.9", buy: 126_000_000, sell: 130_000_000,
                source: "PNJ", asOf: date, timeKind: .board, boardTime: date, fetched: date
            ),
        ]
    }
}

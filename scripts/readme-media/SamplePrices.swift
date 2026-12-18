import Foundation

/// Round, invented prices, saved where the app's own services keep their last download. The fixed old
/// date makes Tally call them stale, so a picture never passes them off as live.
enum SamplePrices {
    static func save(in folder: URL) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // Units per US dollar, so one BTC is 100,000 USD.
        let rates: [String: Any] = ["date": "2025-01-01", "usd": ["usd": 1, "vnd": 25_000, "eur": 0.95, "btc": 0.00001]]
        try JSONSerialization.data(withJSONObject: rates).write(to: folder.appending(path: "exchange-rates.json"))

        let date = ISO8601DateFormatter().date(from: "2025-01-01T09:00:00Z")!.timeIntervalSinceReferenceDate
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
    }
}

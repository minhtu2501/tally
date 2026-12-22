import Foundation

/// Round, invented prices, saved where the app's own services keep their last download. One timestamp
/// taken per render run stamps the daily rate table, stocks, and gold so footers stay current and
/// light/dark pairs match while every figure remains fictional and fixed.
enum SamplePrices {
    private static let runDate: Date = {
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

    static func save(in folder: URL) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // Units per US dollar, so one BTC is 100,000 USD.
        let rates: [String: Any] = ["date": utcDay, "usd": ["usd": 1, "vnd": 25_000, "eur": 0.95, "btc": 0.00001]]
        try JSONSerialization.data(withJSONObject: rates).write(to: folder.appending(path: "exchange-rates.json"))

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

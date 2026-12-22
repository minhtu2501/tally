import Foundation

/// Own one service per cache file. Capture a snapshot before evaluating a document.
public actor CurrencyRateService {
    public typealias Transport = @Sendable (URLRequest) async throws -> (Data, URLResponse)

    private static let endpoints = [
        URL(string: "https://cdn.jsdelivr.net/npm/@fawazahmed0/currency-api@latest/v1/currencies/usd.json")!,
        URL(string: "https://latest.currency-api.pages.dev/v1/currencies/usd.json")!,
    ]
    private static let currencyCodes = Set(Locale.Currency.isoCurrencies.map(\.identifier))

    /// Both sources publish one table per UTC day, at a time that varies.
    private static let currentLifetime: TimeInterval = 12 * 60 * 60
    private static let outdatedLifetime: TimeInterval = 60 * 60

    private let cacheURL: URL
    private let now: @Sendable () -> Date
    private let transport: Transport
    private var table: USDRateTable?
    /// When a source last answered.
    private var fetched: Date?
    private var schedule = RefreshSchedule()
    private var source: ExchangeRate.Source = .cache

    public init(
        cacheURL: URL = URL.applicationSupportDirectory.appending(path: "Tally/exchange-rates.json"),
        now: @escaping @Sendable () -> Date = { .now },
        transport: Transport? = nil
    ) {
        self.cacheURL = cacheURL
        self.now = now
        self.transport = transport ?? { try await PriceRequest.send($0) }
        if let data = try? Data(contentsOf: cacheURL) {
            table = try? Self.decode(data)
            fetched = try? cacheURL.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
        }
    }

    public func snapshot() -> ExchangeRateSnapshot {
        ExchangeRateSnapshot(table: table, source: source)
    }

    /// Whether an automatic refresh is worthwhile: a table dated today lasts for hours, an older one is
    /// checked hourly until today's is out, and failures wait longer each time.
    public func needsRefresh() -> Bool {
        let date = now()
        guard schedule.allowsAttempt(at: date) else { return false }
        guard let table, let fetched else { return true }
        let age = date.timeIntervalSince(fetched)
        // A negative age means the Mac's clock was moved back.
        return age < 0 || age >= (isCurrent(table, at: date) ? Self.currentLifetime : Self.outdatedLifetime)
    }

    /// Fetch and persist current quotes, however old the last ones are. A failed refresh leaves the
    /// current snapshot available.
    public func refresh() async throws {
        let started = now()
        schedule.begin(at: started)
        do {
            try await update()
            fetched = started
            schedule.succeed()
        } catch {
            schedule.fail(at: started)
            throw error
        }
    }

    private func update() async throws {
        let (data, incoming) = try await fetchQuotes()
        try Task.checkCancellation()
        if let table, table.asOf > incoming.asOf { return }

        try FileManager.default.createDirectory(at: cacheURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: cacheURL, options: .atomic)
        table = incoming
        source = .refreshed
    }

    private func isCurrent(_ table: USDRateTable, at date: Date) -> Bool {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return table.asOf >= calendar.startOfDay(for: date)
    }

    /// The first source can lag a day behind the second, so a table older than today is compared with
    /// the other source's and the newer one wins.
    private func fetchQuotes() async throws -> (Data, USDRateTable) {
        var newest: (data: Data, table: USDRateTable)?
        var lastError: Error = URLError(.badServerResponse)
        for endpoint in Self.endpoints {
            try Task.checkCancellation()
            do {
                let (data, response) = try await PriceRequest.answer(to: PriceRequest.make(endpoint), through: transport)
                guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                    throw URLError(.badServerResponse)
                }
                let table = try Self.decode(data)
                if newest.map({ table.asOf > $0.table.asOf }) ?? true { newest = (data, table) }
                if isCurrent(table, at: now()) { break }
            } catch {
                lastError = error
            }
        }
        try Task.checkCancellation()
        guard let newest else { throw lastError }
        return newest
    }

    private struct Payload: Decodable {
        let date: String
        let usd: [String: Decimal]
    }

    static func decode(_ data: Data) throws -> USDRateTable {
        let payload = try JSONDecoder().decode(Payload.self, from: data)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        guard let asOf = GregorianDay.parse(payload.date, calendar: calendar), payload.usd["usd"] == 1 else {
            throw URLError(.cannotDecodeContentData)
        }

        var quotes: [String: Decimal] = [:]
        for (key, value) in payload.usd where key == key.lowercased() && value.isFinite && value > 0 {
            let code = key.uppercased()
            if currencyCodes.contains(code) { quotes[code] = value }
        }
        guard quotes.count > 1 else { throw URLError(.cannotDecodeContentData) }
        var coinQuotes: [String: Decimal] = [:]
        for coin in CoinCatalog.coins {
            if let key = coin.dailyTableKey, let quote = payload.usd[key], quote.isFinite, quote > 0 {
                coinQuotes[coin.symbol] = quote
            }
        }
        return USDRateTable(asOf: asOf, quotes: quotes, coinQuotes: coinQuotes)
    }
}

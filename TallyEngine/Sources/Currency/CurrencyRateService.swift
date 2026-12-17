import Foundation

/// Own one service per cache file. Capture a snapshot before evaluating a document.
public actor CurrencyRateService {
    public typealias Transport = @Sendable (URLRequest) async throws -> (Data, URLResponse)

    private static let endpoints = [
        URL(string: "https://cdn.jsdelivr.net/npm/@fawazahmed0/currency-api@latest/v1/currencies/usd.json")!,
        URL(string: "https://latest.currency-api.pages.dev/v1/currencies/usd.json")!,
    ]
    private static let currencyCodes = Set(Locale.Currency.isoCurrencies.map(\.identifier))

    private let cacheURL: URL
    private let transport: Transport
    private var table: USDRateTable?
    private var source: ExchangeRate.Source = .cache

    public init(
        cacheURL: URL = URL.applicationSupportDirectory.appending(path: "Tally/exchange-rates.json"),
        transport: @escaping Transport = { try await URLSession.shared.data(for: $0) }
    ) {
        self.cacheURL = cacheURL
        self.transport = transport
        if let data = try? Data(contentsOf: cacheURL) {
            table = try? Self.decode(data)
        }
    }

    public func snapshot() -> ExchangeRateSnapshot {
        ExchangeRateSnapshot(table: table, source: source)
    }

    /// Fetch and persist current quotes. A failed refresh leaves the current snapshot available.
    public func refresh() async throws {
        let (data, incoming) = try await fetchQuotes()
        try Task.checkCancellation()
        if let table, table.asOf > incoming.asOf { return }

        try FileManager.default.createDirectory(at: cacheURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: cacheURL, options: .atomic)
        table = incoming
        source = .refreshed
    }

    private func fetchQuotes() async throws -> (Data, USDRateTable) {
        var lastError: Error = URLError(.badServerResponse)
        for endpoint in Self.endpoints {
            try Task.checkCancellation()
            do {
                let request = URLRequest(url: endpoint, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
                let (data, response) = try await transport(request)
                guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                    throw URLError(.badServerResponse)
                }
                return (data, try Self.decode(data))
            } catch {
                lastError = error
            }
        }
        try Task.checkCancellation()
        throw lastError
    }

    private struct Payload: Decodable {
        let date: String
        let usd: [String: Decimal]
    }

    private static func decode(_ data: Data) throws -> USDRateTable {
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
        return USDRateTable(asOf: asOf, quotes: quotes)
    }
}

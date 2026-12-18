import Foundation

/// Looks up and caches quotes for the tickers a note uses. Own one service per cache file.
public actor StockPriceService {
    private static let refreshInterval: TimeInterval = 5 * 60
    private static let unlistedInterval: TimeInterval = 24 * 60 * 60
    /// A listing whose last trade is older than this counts as not listed.
    private static let longestSilence: TimeInterval = 30 * 24 * 60 * 60

    private struct Cache: Codable {
        var listings: [String: StockSnapshot.Listing] = [:]
        var markets: [String: StockMarket] = [:]
        /// Waits after a refusal or error, by provider; it gets no request for any ticker until then.
        var backoffs: [String: RefreshSchedule]?
        /// Yahoo's wait, from a build that had no other provider.
        var backoff: RefreshSchedule?
    }

    private enum Answer {
        case listed, unlisted
        /// The provider did not answer, or must not be asked yet.
        case unknown
    }

    /// The first failure of each provider in one pass.
    private struct Failure: LocalizedError {
        var errors: [StockProvider: any Error] = [:]

        var errorDescription: String? {
            StockProvider.allCases
                .compactMap { provider in errors[provider].map { "\(provider.name): \($0.localizedDescription)" } }
                .joined(separator: " ")
        }
    }

    private let cacheURL: URL
    private let now: @Sendable () -> Date
    private let sources: [StockProvider: any StockQuoteSource]
    private var known = StockSnapshot()
    private var backoffs: [StockProvider: RefreshSchedule] = [:]
    /// What each provider did in the current pass.
    private var answered: Set<StockProvider> = []
    private var failure = Failure()
    private var queue: Set<StockTicker> = []
    private var running: Task<Void, any Error>?

    public init(
        cacheURL: URL, now: @escaping @Sendable () -> Date = { .now },
        yahoo: any StockQuoteSource = YahooFinance(), vndirect: any StockQuoteSource = VNDirect()
    ) {
        self.cacheURL = cacheURL
        self.now = now
        sources = [.yahoo: yahoo, .vndirect: vndirect]
        if let data = try? Data(contentsOf: cacheURL), let cache = try? JSONDecoder().decode(Cache.self, from: data) {
            known.listings = cache.listings.filter { $0.value.quote.map { $0.price.isFinite && $0.price > 0 } ?? true }
            // An earlier build remembered the US for tickers that mean a company on HNX or UPCoM.
            known.markets = cache.markets.filter { StockTicker(symbol: $0.key, market: nil).candidateMarkets.contains($0.value) }
            for provider in StockProvider.allCases { backoffs[provider] = cache.backoffs?[provider.rawValue] }
            if backoffs[.yahoo] == nil { backoffs[.yahoo] = cache.backoff }
        }
    }

    /// The last known quotes, available offline.
    public func snapshot() -> StockSnapshot { known }

    /// Looks up the tickers that are due, one request at a time. Stops asking a provider at its first
    /// refusal or error, keeps the known quotes, and waits longer after each failure.
    public func refresh(for tickers: Set<StockTicker>, isActive: Bool) async throws {
        guard isActive, !tickers.isEmpty else { return }
        // Overlapping calls join one pass, so no ticker is asked for twice.
        queue.formUnion(tickers)
        if let running { return try await running.value }
        let pass = Task { try await drainQueue() }
        running = pass
        try await pass.value
    }

    private func drainQueue() async throws {
        defer {
            running = nil
            queue = []
            answered = []
            failure = Failure()
        }
        while let ticker = queue.min(by: { $0.description < $1.description }) {
            queue.remove(ticker)
            await resolve(ticker)
        }
        for provider in answered where failure.errors[provider] == nil && backoffs[provider] != nil {
            backoffs[provider] = nil
            save()
        }
        if !failure.errors.isEmpty { throw failure }
    }

    private func resolve(_ ticker: StockTicker) async {
        for market in known.candidates(for: ticker) {
            switch await check(ticker, in: market) {
            case .listed:
                if ticker.market == nil, known.markets[ticker.symbol] == nil {
                    known.markets[ticker.symbol] = market
                    save()
                }
                return
            case .unknown:
                return
            case .unlisted:
                continue
            }
        }
    }

    private func check(_ ticker: StockTicker, in market: StockMarket) async -> Answer {
        let key = StockSnapshot.key(for: ticker, in: market)
        if let listing = known.listings[key] {
            let age = now().timeIntervalSince(listing.checked)
            let interval = listing.isUnlisted ? Self.unlistedInterval : Self.refreshInterval
            // A negative age means the Mac's clock was moved back.
            if age >= 0, age < interval {
                return listing.quote != nil ? .listed : listing.isUnlisted ? .unlisted : .unknown
            }
        }

        let provider = ticker.provider
        guard let source = sources[provider], backoffs[provider]?.allowsAttempt(at: now()) ?? true else { return .unknown }
        var listing = known.listings[key] ?? .init(checked: now())
        let incoming: StockQuote?
        do {
            incoming = try await source.quote(for: ticker.symbol, in: market, now: now())
        } catch {
            backoffs[provider, default: RefreshSchedule()].fail(at: now(), retryAfter: (error as? HTTPFailure)?.retryAfter)
            failure.errors[provider] = error
            save()
            return .unknown
        }
        answered.insert(provider)
        listing.checked = now()
        if let incoming, isLive(incoming) {
            listing.quote = incoming
        } else if listing.quote.map({ !isLive($0) }) ?? true {
            // One empty answer does not erase a recent quote.
            listing.quote = nil
        }
        listing.isUnlisted = listing.quote == nil
        known.listings[key] = listing
        save()
        return listing.isUnlisted ? .unlisted : .listed
    }

    private func isLive(_ quote: StockQuote) -> Bool {
        now().timeIntervalSince(quote.asOf) <= Self.longestSilence
    }

    /// Quotes stay usable in memory when the disk cannot be written.
    private func save() {
        let cache = Cache(
            listings: known.listings, markets: known.markets,
            backoffs: Dictionary(uniqueKeysWithValues: backoffs.map { ($0.key.rawValue, $0.value) })
        )
        try? FileManager.default.createDirectory(at: cacheURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(cache).write(to: cacheURL, options: .atomic)
    }
}

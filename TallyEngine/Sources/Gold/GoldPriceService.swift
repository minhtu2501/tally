import Foundation

/// Fetches and caches gold prices while a note uses gold. Own one service per cache file.
public actor GoldPriceService {
    private struct Cache: Codable {
        var quotes: [String: GoldQuote] = [:]
        /// Each source's wait, by its id.
        var schedules: [String: RefreshSchedule] = [:]
    }

    private let cacheURL: URL
    private let now: @Sendable () -> Date
    /// Asked in order. A later source is asked only for a kind of gold the ones before it could not supply.
    private let sources: [any GoldPriceSource]
    private var known = GoldSnapshot()
    private var schedules: [String: RefreshSchedule] = [:]
    /// World gold in dong per lượng, to compare prices with.
    private var worldPrice: Decimal?
    private var queue: Set<GoldType> = []
    private var running: Task<Bool, any Error>?

    public init(
        cacheURL: URL, now: @escaping @Sendable () -> Date = { .now },
        sources: [any GoldPriceSource] = [PNJGold(), PNJGoldBoard()]
    ) {
        self.cacheURL = cacheURL
        self.now = now
        self.sources = sources
        if let data = try? Data(contentsOf: cacheURL), let cache = try? JSONDecoder().decode(Cache.self, from: data) {
            for (key, quote) in cache.quotes where key == quote.type.rawValue && quote.hasSoundPrices {
                known.quotes[quote.type] = quote
            }
            schedules = cache.schedules
        }
    }

    /// The last known prices, available offline.
    public func snapshot() -> GoldSnapshot { known }

    /// Refreshes the prices of `types` that are over five minutes old, and only while the app is active. Each
    /// source gets at most one request every five minutes, and waits longer after a failure or as long as it
    /// asks. `rates` has world gold, which a price is compared with. Throws when it asked and got no price for
    /// any of `types` that needed one.
    public func refresh(for types: Set<GoldType>, isActive: Bool, rates: ExchangeRateSnapshot? = nil) async throws {
        _ = try await refreshAndReport(for: types, isActive: isActive, rates: rates)
    }

    /// Does what `refresh` does, and returns whether a request brought prices, also when they are the ones
    /// already known; false when none was sent.
    public func refreshAndReport(for types: Set<GoldType>, isActive: Bool, rates: ExchangeRateSnapshot? = nil) async throws -> Bool {
        guard isActive, !types.isEmpty else { return false }
        worldPrice = GoldQuote.worldPrice(in: rates, at: now())
        // Overlapping calls share one round. On its own, the second would find the first board busy and ask
        // the fallback for nothing.
        queue.formUnion(types)
        if let running { return try await running.value }
        let round = Task { try await drainQueue() }
        running = round
        return try await round.value
    }

    private func drainQueue() async throws -> Bool {
        defer { running = nil }
        var gotPrices = false
        var failure: (any Error)?
        while !queue.isEmpty {
            let types = queue
            queue = []
            do { if try await refresh(types) { gotPrices = true } } catch { failure = failure ?? error }
        }
        if let failure { throw failure }
        return gotPrices
    }

    private func refresh(_ types: Set<GoldType>) async throws -> Bool {
        let due = types.filter { !isFresh($0) }
        var missing = due
        var wasAsked = false
        var failure: (any Error)?
        for source in sources where !missing.isDisjoint(with: source.types) {
            guard schedules[source.id]?.allowsAttempt(at: now()) ?? true else { continue }
            wasAsked = true
            do {
                missing.subtract(try await ask(source))
            } catch {
                failure = failure ?? error
            }
        }
        if wasAsked, missing == due { throw failure ?? NoUsableGoldPrice() }
        return wasAsked
    }

    private func isFresh(_ type: GoldType) -> Bool {
        guard let quote = known.quotes[type] else { return false }
        let age = now().timeIntervalSince(quote.fetched)
        // A negative age means the Mac's clock was moved back.
        return age >= 0 && age < RefreshSchedule.interval
    }

    /// Sends one request and returns the kinds of gold it brought up to date.
    private func ask(_ source: any GoldPriceSource) async throws -> Set<GoldType> {
        schedules[source.id, default: RefreshSchedule()].begin(at: now())
        save()
        defer { save() }
        do {
            let listed = try await source.quotes(now: now())
            let usable = listed.filter { $0.isInScale(world: worldPrice) }
            guard !usable.isEmpty else { throw NoUsableGoldPrice() }
            schedules[source.id]?.succeed()
            return Set(usable.filter { use($0) }.map(\.type))
        } catch {
            schedules[source.id]?.fail(at: now(), retryAfter: (error as? HTTPFailure)?.retryAfter)
            throw error
        }
    }

    /// Replaces the known price, unless it is a newer one from the same board. The two boards' times mean
    /// different things, so they are not compared; what a board lists now is the price. Returns false for an
    /// older answer.
    private func use(_ quote: GoldQuote) -> Bool {
        if let last = known.quotes[quote.type], last.timeKind == quote.timeKind, quote.asOf < last.asOf { return false }
        known.quotes[quote.type] = quote
        return true
    }

    /// Prices stay usable in memory when the disk cannot be written.
    private func save() {
        let cache = Cache(quotes: Dictionary(uniqueKeysWithValues: known.quotes.map { ($0.key.rawValue, $0.value) }),
                          schedules: schedules)
        try? FileManager.default.createDirectory(at: cacheURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(cache).write(to: cacheURL, options: .atomic)
    }
}

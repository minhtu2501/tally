import Foundation

/// The price of one coin in US dollars at a moment reported by the source.
public struct CoinPrice: Codable, Equatable, Sendable {
    public let usd: Decimal
    public let asOf: Date

    public init(usd: Decimal, asOf: Date) {
        self.usd = usd
        self.asOf = asOf
    }

    func isPlausible(at now: Date) -> Bool {
        // A small allowance covers a Mac clock that runs behind; a later date would pin a price forever.
        usd.isFinite && usd > 0 && asOf.timeIntervalSince1970 > 0 && asOf.timeIntervalSince(now) < 24 * 60 * 60
    }
}

/// CoinGecko's public endpoint, which needs no key.
enum CoinGeckoClient {
    /// The whole fixed list in one request, so a request never reveals which coins a note uses.
    static var request: URLRequest {
        let ids = CoinCatalog.coins.map(\.coinGeckoID).joined(separator: ",")
        return PriceRequest.make(URL(string:
            "https://api.coingecko.com/api/v3/simple/price?ids=\(ids)&vs_currencies=usd&include_last_updated_at=true")!)
    }

    /// Keeps the valid prices and drops malformed ones; throws when none is valid.
    static func decode(_ data: Data, now: Date) throws -> [String: CoinPrice] {
        let payload = try JSONDecoder().decode([String: Entry].self, from: data)
        var prices: [String: CoinPrice] = [:]
        for coin in CoinCatalog.coins {
            if let price = payload[coin.coinGeckoID]?.price, price.isPlausible(at: now) { prices[coin.symbol] = price }
        }
        guard !prices.isEmpty else { throw URLError(.cannotDecodeContentData) }
        return prices
    }

    private struct Entry: Decodable {
        let price: CoinPrice?

        private enum Key: String, CodingKey {
            case usd, updated = "last_updated_at"
        }

        init(from decoder: any Decoder) throws {
            guard let values = try? decoder.container(keyedBy: Key.self),
                  let usd = try? values.decode(Decimal.self, forKey: .usd),
                  let updated = try? values.decode(Double.self, forKey: .updated) else {
                price = nil
                return
            }
            price = CoinPrice(usd: usd, asOf: Date(timeIntervalSince1970: updated))
        }
    }
}

/// Fetches coin prices and keeps them in memory only, for at most a day: CoinGecko's terms discourage
/// storing its data. Only the request schedule is written to disk. Own one service per schedule file.
public actor CoinPriceService {
    public typealias Transport = @Sendable (URLRequest) async throws -> (Data, URLResponse)

    private static let lifetime: TimeInterval = 24 * 60 * 60

    private struct Fetched {
        let price: CoinPrice
        let date: Date
    }

    /// The file an earlier build kept, which also held prices.
    private struct LegacyCache: Decodable {
        let schedule: RefreshSchedule
    }

    private let scheduleURL: URL
    private let now: @Sendable () -> Date
    private let transport: Transport
    private var known: [String: Fetched] = [:]
    private var schedule = RefreshSchedule()

    public init(
        scheduleURL: URL,
        now: @escaping @Sendable () -> Date = { .now },
        transport: Transport? = nil
    ) {
        self.scheduleURL = scheduleURL
        self.now = now
        self.transport = transport ?? { try await PriceRequest.send($0) }
        let stored = try? JSONDecoder().decode(RefreshSchedule.self, from: Data(contentsOf: scheduleURL))
        let legacyURL = scheduleURL.deletingLastPathComponent().appending(path: "coin-prices.json")
        let legacy = try? Data(contentsOf: legacyURL)
        if let schedule = stored ?? legacy.flatMap({ try? JSONDecoder().decode(LegacyCache.self, from: $0).schedule }) {
            self.schedule = schedule
        }
        if legacy != nil {
            // Keep its wait, so that upgrading does not send an extra request.
            if stored == nil { Self.save(schedule, to: scheduleURL) }
            try? FileManager.default.removeItem(at: legacyURL)
        }
    }

    /// The prices fetched in the last day, by symbol.
    public func prices() -> [String: CoinPrice] {
        dropExpired()
        return known.mapValues(\.price)
    }

    /// When the oldest fetched price must be dropped, or nil without any price.
    public func nextExpiry() -> Date? {
        known.values.map(\.date).min()?.addingTimeInterval(Self.lifetime)
    }

    /// Sends at most one request, and only when a note uses a coin, the app is active, and the last
    /// attempt is old enough. A failure keeps the known prices and lengthens the wait. Returns whether a
    /// request brought prices, also when they are the ones already known; false when none was sent.
    @discardableResult
    public func refresh(for usedCoins: Set<String>, isActive: Bool) async throws -> Bool {
        guard isActive, !usedCoins.isEmpty, schedule.allowsAttempt(at: now()) else { return false }
        schedule.begin(at: now())
        Self.save(schedule, to: scheduleURL)
        do {
            let (data, response) = try await PriceRequest.answer(to: CoinGeckoClient.request, through: transport)
            try HTTPFailure.check(response, now: now())
            let date = now()
            let incoming = try CoinGeckoClient.decode(data, now: date).mapValues { Fetched(price: $0, date: date) }
            dropExpired()
            known.merge(incoming) { known, new in new.price.asOf >= known.price.asOf ? new : known }
            schedule.succeed()
            Self.save(schedule, to: scheduleURL)
            return true
        } catch {
            schedule.fail(at: now(), retryAfter: (error as? HTTPFailure)?.retryAfter)
            Self.save(schedule, to: scheduleURL)
            throw error
        }
    }

    private func dropExpired() {
        let date = now()
        known = known.filter { date.timeIntervalSince($0.value.date) < Self.lifetime }
    }

    private static func save(_ schedule: RefreshSchedule, to url: URL) {
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(schedule).write(to: url, options: .atomic)
    }
}

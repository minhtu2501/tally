import Foundation
import XCTest
@testable import TallyEngine

/// Recorded responses and a transport that never touches the network.
enum CoinFixtures {
    /// 2026-12-18 04:30 UTC, shortly after the recorded CoinGecko response.
    static let now = Date(timeIntervalSince1970: 1_797_568_200)
    static let recordedAt = Date(timeIntervalSince1970: 1_797_567_038)

    /// CoinGecko `/simple/price`, recorded 2026-12-18 and trimmed to the coins the tests use.
    static let coinGecko = """
        {"bitcoin":{"usd":44731,"last_updated_at":1797567029},
         "ethereum":{"usd":1427.01,"last_updated_at":1797567029},
         "tether":{"usd":0.998819,"last_updated_at":1797567038},
         "solana":{"usd":55.57,"last_updated_at":1797567038},
         "dogecoin":{"usd":0.04578854,"last_updated_at":1797567038},
         "the-open-network":{"usd":0.754184,"last_updated_at":1797567038},
         "pepe":{"usd":3.74e-06,"last_updated_at":1797567038}}
        """

    /// A daily currency-api table. `ton` is deliberately present: Tally must not trust that key.
    static func dailyTable(date: String = "2026-12-17", extra: String = "") -> String {
        """
        {"date":"\(date)","usd":{"usd":1,"vnd":26000,"eur":0.9,"btc":0.000025,"eth":0.0007,\
        "sol":0.018,"pepe":250000,"ton":5,"mnt":3600\(extra)}}
        """
    }

    static func temporaryFolder() -> URL {
        FileManager.default.temporaryDirectory.appending(path: "TallyCoinTests-\(UUID().uuidString)")
    }

    static func decimal(_ text: String) -> Decimal { Decimal(string: text, locale: Locale(identifier: "en_US_POSIX"))! }

    /// The snapshot after both sources have loaded the fixtures above.
    static func snapshot(live: [String: CoinPrice]? = nil, daily: String? = dailyTable()) -> ExchangeRateSnapshot {
        let table = daily.map { try! CurrencyRateService.decode(Data($0.utf8)) }
        let prices = live ?? (try! CoinGeckoClient.decode(Data(coinGecko.utf8), now: now))
        return ExchangeRateSnapshot(table: table, source: .cache).with(coinPrices: prices)
    }

    static func evaluate(
        _ document: String, locale: Locale = Locale(identifier: "en_US"), snapshot: ExchangeRateSnapshot? = nil
    ) throws -> [LineResult] {
        let base = AcceptanceEnvironment.context(units: TallyUnits(), dates: CalendarDateEvaluator())
        let context = EvaluationContext(
            units: base.units, exchangeRates: snapshot ?? Self.snapshot(), dates: base.dates,
            clock: base.clock, timeZones: base.timeZones
        )
        return try TallyEvaluator(parser: TallyParser(locale: locale)).evaluate(document, context: context)
    }

    /// Displayed results, one per line; an empty string is a blank result.
    static func display(
        _ document: String, locale: Locale = Locale(identifier: "en_US"), precision: Int = 6,
        snapshot: ExchangeRateSnapshot? = nil
    ) throws -> [String] {
        try evaluate(document, locale: locale, snapshot: snapshot).map { result in
            guard case let .value(value) = result.kind else { return "" }
            return TallyFormatter(precision: precision).format(value, locale: locale, isMarketDerived: result.isMarketDerived)
        }
    }
}

/// Answers requests from a script and records them.
actor ScriptedTransport {
    struct Reply: Sendable {
        var status = 200
        var headers: [String: String] = [:]
        var body = ""
        var error: URLError?
    }

    private(set) var requests: [URLRequest] = []
    private var replies: [Reply]

    init(_ replies: [Reply]) { self.replies = replies }

    func send(_ request: URLRequest) throws -> (Data, URLResponse) {
        requests.append(request)
        guard !replies.isEmpty else { throw URLError(.notConnectedToInternet) }
        let reply = replies.removeFirst()
        if let error = reply.error { throw error }
        let response = HTTPURLResponse(url: request.url!, statusCode: reply.status, httpVersion: nil, headerFields: reply.headers)!
        return (Data(reply.body.utf8), response)
    }
}

/// A clock the test moves by hand.
final class TestClock: @unchecked Sendable {
    private let lock = NSLock()
    private var date: Date
    init(_ date: Date) { self.date = date }
    var now: Date { lock.withLock { date } }
    func advance(_ seconds: TimeInterval) { lock.withLock { date += seconds } }
}

import Foundation
import XCTest
@testable import TallyEngine

final class CoinPriceTests: XCTestCase {
    private var folder: URL!
    private var schedule: URL { folder.appending(path: "coin-requests.json") }
    /// Written by the first build with coins, which stored prices.
    private var legacyCache: URL { folder.appending(path: "coin-prices.json") }

    override func setUp() { folder = CoinFixtures.temporaryFolder() }
    override func tearDown() { try? FileManager.default.removeItem(at: folder) }

    private func service(_ transport: ScriptedTransport, clock: TestClock) -> CoinPriceService {
        CoinPriceService(scheduleURL: schedule, now: { clock.now }, transport: { try await transport.send($0) })
    }

    // MARK: Request

    func testRequestIsOneBatchThatRevealsNothing() async throws {
        let transport = ScriptedTransport([.init(body: CoinFixtures.coinGecko)])
        let service = service(transport, clock: TestClock(CoinFixtures.now))
        try await service.refresh(for: ["PEPE"], isActive: true)

        let requests = await transport.requests
        XCTAssertEqual(requests.count, 1)
        let components = try XCTUnwrap(URLComponents(url: requests[0].url!, resolvingAgainstBaseURL: false))
        XCTAssertEqual(components.host, "api.coingecko.com")
        XCTAssertEqual(components.path, "/api/v3/simple/price")
        let query = Dictionary(uniqueKeysWithValues: components.queryItems!.map { ($0.name, $0.value) })
        XCTAssertEqual(query["ids"], CoinCatalog.coins.map(\.coinGeckoID).joined(separator: ","))
        XCTAssertEqual(query["vs_currencies"], "usd")
        XCTAssertEqual(query["include_last_updated_at"], "true")
        assertAnonymous(requests[0])
    }

    func testDailyTableRequestIsAnonymousToo() async throws {
        let transport = ScriptedTransport([.init(body: CoinFixtures.dailyTable())])
        let service = CurrencyRateService(cacheURL: folder.appending(path: "rates.json"), transport: { try await transport.send($0) })
        try await service.refresh()
        assertAnonymous(await transport.requests[0])
    }

    private func assertAnonymous(_ request: URLRequest, line: UInt = #line) {
        XCTAssertEqual(request.allHTTPHeaderFields, [
            "User-Agent": "CurrencyClient/1.0", "Accept-Language": "en", "Accept": "application/json",
        ], line: line)
        XCTAssertFalse(request.httpShouldHandleCookies, line: line)
        XCTAssertNil(request.httpBody, line: line)
    }

    // MARK: When a request is allowed

    func testNoRequestWithoutACoinOrWhileInactive() async throws {
        let transport = ScriptedTransport([.init(body: CoinFixtures.coinGecko)])
        let service = service(transport, clock: TestClock(CoinFixtures.now))
        try await service.refresh(for: [], isActive: true)
        try await service.refresh(for: ["BTC"], isActive: false)
        let count = await transport.requests.count
        XCTAssertEqual(count, 0)
    }

    func testAtMostOneRequestEveryFiveMinutesEvenAfterARelaunch() async throws {
        let transport = ScriptedTransport(Array(repeating: .init(body: CoinFixtures.coinGecko), count: 3))
        let clock = TestClock(CoinFixtures.now)
        let first = service(transport, clock: clock)
        try await first.refresh(for: ["BTC"], isActive: true)
        clock.advance(299)
        try await first.refresh(for: ["BTC"], isActive: true)
        try await service(transport, clock: clock).refresh(for: ["BTC"], isActive: true)
        var count = await transport.requests.count
        XCTAssertEqual(count, 1)
        clock.advance(1)
        try await first.refresh(for: ["BTC"], isActive: true)
        count = await transport.requests.count
        XCTAssertEqual(count, 2)
    }

    func testSimultaneousRefreshesShareOneRequest() async throws {
        let transport = ScriptedTransport(Array(repeating: .init(body: CoinFixtures.coinGecko), count: 8))
        let service = service(transport, clock: TestClock(CoinFixtures.now))
        try await withThrowingTaskGroup(of: Void.self) { group in
            for _ in 0..<8 { group.addTask { _ = try await service.refresh(for: ["BTC"], isActive: true) } }
            try await group.waitForAll()
        }
        let count = await transport.requests.count
        XCTAssertEqual(count, 1)
    }

    // MARK: Back-off

    func testTooManyRequestsBacksOffAndKeepsPrices() async throws {
        let transport = ScriptedTransport([
            .init(body: CoinFixtures.coinGecko), .init(status: 429), .init(status: 429), .init(body: CoinFixtures.coinGecko),
        ])
        let clock = TestClock(CoinFixtures.now)
        let service = service(transport, clock: clock)
        func requestsAfterRefresh() async -> Int {
            _ = try? await service.refresh(for: ["BTC"], isActive: true)
            return await transport.requests.count
        }
        var count = await requestsAfterRefresh()
        XCTAssertEqual(count, 1)
        clock.advance(300)
        count = await requestsAfterRefresh() // 429: one request, no retry
        XCTAssertEqual(count, 2)
        clock.advance(300)
        count = await requestsAfterRefresh() // still waiting
        XCTAssertEqual(count, 2)
        clock.advance(300)
        count = await requestsAfterRefresh() // 10 minutes later; second 429
        XCTAssertEqual(count, 3)
        clock.advance(1_199)
        count = await requestsAfterRefresh()
        XCTAssertEqual(count, 3)
        clock.advance(1)
        count = await requestsAfterRefresh()
        XCTAssertEqual(count, 4)
        let bitcoin = await service.prices()["BTC"]
        XCTAssertEqual(bitcoin?.usd, 44_731)
    }

    func testRetryAfterHeaderIsHonoured() async throws {
        let transport = ScriptedTransport([.init(status: 429, headers: ["Retry-After": "7200"]), .init(body: CoinFixtures.coinGecko)])
        let clock = TestClock(CoinFixtures.now)
        let service = service(transport, clock: clock)
        do {
            try await service.refresh(for: ["BTC"], isActive: true)
            XCTFail("Expected the refresh to fail")
        } catch {}
        clock.advance(7_199)
        try await service.refresh(for: ["BTC"], isActive: true)
        var count = await transport.requests.count
        XCTAssertEqual(count, 1)
        clock.advance(1)
        try await service.refresh(for: ["BTC"], isActive: true)
        count = await transport.requests.count
        XCTAssertEqual(count, 2)
    }

    func testErrorsAndMalformedBodiesBackOffWithoutRetrying() async throws {
        for reply in [ScriptedTransport.Reply(error: URLError(.timedOut)), .init(status: 500), .init(body: "<html>"), .init(body: "{}")] {
            try? FileManager.default.removeItem(at: folder)
            let transport = ScriptedTransport([reply, reply])
            let clock = TestClock(CoinFixtures.now)
            let service = service(transport, clock: clock)
            for _ in 0..<3 { _ = try? await service.refresh(for: ["BTC"], isActive: true) }
            clock.advance(599)
            _ = try? await service.refresh(for: ["BTC"], isActive: true)
            let count = await transport.requests.count
            XCTAssertEqual(count, 1)
            let prices = await service.prices()
            XCTAssertTrue(prices.isEmpty)
        }
    }

    // MARK: Parsing

    func testMalformedPricesAreRejectedOneByOne() throws {
        let prices = try CoinGeckoClient.decode(Data("""
            {"bitcoin":{"usd":44731.12,"last_updated_at":1797567029},
             "ethereum":{"usd":0,"last_updated_at":1797567029},
             "tether":{"usd":-1,"last_updated_at":1797567029},
             "solana":{"usd":"55","last_updated_at":1797567029},
             "ripple":{"usd":null,"last_updated_at":1797567029},
             "cardano":{"usd":1e999,"last_updated_at":1797567029},
             "tron":{"usd":0.27},
             "dogecoin":{"usd":0.04,"last_updated_at":1897567029},
             "sui":{"usd":0.5,"last_updated_at":0},
             "pepe":[],
             "made-up-coin":{"usd":5,"last_updated_at":1797567029}}
            """.utf8), now: CoinFixtures.now)
        XCTAssertEqual(prices, ["BTC": CoinPrice(usd: CoinFixtures.decimal("44731.12"), asOf: Date(timeIntervalSince1970: 1_797_567_029))])
    }

    func testTinyPricesDecodeExactly() throws {
        let prices = try CoinGeckoClient.decode(Data(CoinFixtures.coinGecko.utf8), now: CoinFixtures.now)
        XCTAssertEqual(prices["PEPE"]?.usd, CoinFixtures.decimal("0.00000374"))
        XCTAssertEqual(prices["ETH"]?.usd, CoinFixtures.decimal("1427.01"))
    }

    func testOlderResponseNeverReplacesANewerPrice() async throws {
        let older = #"{"bitcoin":{"usd":1,"last_updated_at":1797560000},"solana":{"usd":60,"last_updated_at":1797567100}}"#
        let transport = ScriptedTransport([.init(body: CoinFixtures.coinGecko), .init(body: older)])
        let clock = TestClock(CoinFixtures.now)
        let service = service(transport, clock: clock)
        try await service.refresh(for: ["BTC"], isActive: true)
        clock.advance(300)
        try await service.refresh(for: ["BTC"], isActive: true)
        let prices = await service.prices()
        XCTAssertEqual(prices["BTC"]?.usd, 44_731)
        XCTAssertEqual(prices["SOL"]?.usd, 60)
        XCTAssertEqual(prices["ETH"]?.usd, CoinFixtures.decimal("1427.01"))
    }

    // MARK: Offline

    func testPricesStayInMemory() async throws {
        let clock = TestClock(CoinFixtures.now)
        let first = service(ScriptedTransport([.init(body: CoinFixtures.coinGecko)]), clock: clock)
        try await first.refresh(for: ["BTC"], isActive: true)
        let known = await first.prices()
        XCTAssertEqual(known.count, 7)

        let files = try FileManager.default.contentsOfDirectory(atPath: folder.path)
        XCTAssertEqual(files, ["coin-requests.json"])
        let stored = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: schedule)) as? [String: Any])
        XCTAssertEqual(Set(stored.keys), ["nextAttempt", "failures"])

        let relaunched = await service(ScriptedTransport([]), clock: clock).prices()
        XCTAssertEqual(relaunched, [:])
    }

    func testAPriceIsDroppedADayAfterItWasFetched() async throws {
        let clock = TestClock(CoinFixtures.now)
        let onlySolana = #"{"solana":{"usd":60,"last_updated_at":1797570000}}"#
        let service = service(ScriptedTransport([.init(body: CoinFixtures.coinGecko), .init(body: onlySolana)]), clock: clock)
        var expiry = await service.nextExpiry()
        XCTAssertNil(expiry)
        try await service.refresh(for: ["BTC"], isActive: true)
        clock.advance(3_600)
        try await service.refresh(for: ["BTC"], isActive: true)
        expiry = await service.nextExpiry()
        XCTAssertEqual(expiry, CoinFixtures.now.addingTimeInterval(86_400))

        clock.advance(86_400 - 3_601)
        var prices = await service.prices()
        XCTAssertEqual(prices.count, 7)
        clock.advance(1)
        prices = await service.prices()
        XCTAssertEqual(prices.keys.sorted(), ["SOL"], "Solana was fetched an hour later")
        clock.advance(3_600)
        prices = await service.prices()
        XCTAssertEqual(prices, [:])
    }

    func testBackOffSurvivesARelaunch() async throws {
        let transport = ScriptedTransport([.init(status: 429), .init(status: 429), .init(body: CoinFixtures.coinGecko)])
        let clock = TestClock(CoinFixtures.now)
        func requestsAfterRelaunch() async -> Int {
            _ = try? await service(transport, clock: clock).refresh(for: ["BTC"], isActive: true)
            return await transport.requests.count
        }
        for (wait, expected) in [(0, 1), (599, 1), (1, 2), (1_199, 2), (1, 3)] {
            clock.advance(TimeInterval(wait))
            let count = await requestsAfterRelaunch()
            XCTAssertEqual(count, expected, "after \(wait) more seconds")
        }
    }

    func testPricesStoredByTheEarlierBuildAreDeletedButItsWaitIsKept() async throws {
        let clock = TestClock(CoinFixtures.now)
        let nextAttempt = CoinFixtures.now.addingTimeInterval(1_200).timeIntervalSinceReferenceDate
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("""
            {"prices":{"BTC":{"usd":44731,"asOf":\(CoinFixtures.recordedAt.timeIntervalSinceReferenceDate)}},
             "schedule":{"failures":2,"nextAttempt":\(nextAttempt)}}
            """.utf8).write(to: legacyCache)
        let transport = ScriptedTransport([.init(body: CoinFixtures.coinGecko)])
        let upgraded = service(transport, clock: clock)
        XCTAssertFalse(FileManager.default.fileExists(atPath: legacyCache.path))
        let prices = await upgraded.prices()
        XCTAssertEqual(prices, [:])
        clock.advance(1_199)
        try await service(transport, clock: clock).refresh(for: ["BTC"], isActive: true)
        var count = await transport.requests.count
        XCTAssertEqual(count, 0)
        clock.advance(1)
        try await service(transport, clock: clock).refresh(for: ["BTC"], isActive: true)
        count = await transport.requests.count
        XCTAssertEqual(count, 1)
    }

    func testOfflineStartWithOnlyTheDailyTable() async throws {
        let url = folder.appending(path: "exchange-rates.json")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data(CoinFixtures.dailyTable().utf8).write(to: url)
        let snapshot = await CurrencyRateService(cacheURL: url, transport: { _ in throw URLError(.notConnectedToInternet) }).snapshot()
        XCTAssertEqual(try CoinFixtures.display("2 BTC to USD\nTON to USD\n100 USD to VND", snapshot: snapshot),
                       ["80,000 USD", "", "2,600,000 ₫"])
    }

    func testDamagedFilesAreIgnored() async throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("{".utf8).write(to: schedule)
        try Data(#"{"prices":{"BTC":{"usd":-5}}}"#.utf8).write(to: legacyCache)
        let service = service(ScriptedTransport([.init(body: CoinFixtures.coinGecko)]), clock: TestClock(CoinFixtures.now))
        XCTAssertFalse(FileManager.default.fileExists(atPath: legacyCache.path))
        try await service.refresh(for: ["BTC"], isActive: true)
        let prices = await service.prices()
        XCTAssertEqual(prices.count, 7)
    }

    func testCoinWithoutAnyPriceIsBlank() throws {
        let empty = CoinFixtures.snapshot(live: [:], daily: nil)
        XCTAssertEqual(try CoinFixtures.display("BTC to USD\n0.5 BTC\n0.5 BTC to VND\n100 USD to BTC\n100 USD to VND", snapshot: empty),
                       ["", "0.5 BTC", "", "", "2,548,100 ₫"])
    }

    func testABlankCoinResultExplainsItself() throws {
        let offline = CoinFixtures.snapshot(live: [:])
        let results = try CoinFixtures.evaluate("TON to USD\n100 USD to TON\nx = 5 TON to BTC\n5 BTC to USD\n5 TON + 1 GB", snapshot: offline)
        for result in results[0...2] {
            XCTAssertEqual(result.emptyReason, "No price for TON yet. It comes only from CoinGecko, so Tally needs to be online, "
                + "and it isn’t kept after you quit.", result.line.text)
        }
        XCTAssertNil(results[3].emptyReason)
        XCTAssertNil(results[4].emptyReason, "fails for another reason")
        let empty = CoinFixtures.snapshot(live: [:], daily: nil)
        XCTAssertEqual(try CoinFixtures.evaluate("BTC to USD", snapshot: empty)[0].emptyReason,
                       "No price for BTC yet. Tally needs to be online to get one.")
    }

    // MARK: Source precedence

    func testNewerTimestampWins() throws {
        func bitcoin(live: CoinPrice?, dailyDate: String) -> Decimal? {
            CoinFixtures.snapshot(live: live.map { ["BTC": $0] } ?? [:], daily: CoinFixtures.dailyTable(date: dailyDate))
                .rate(from: "BTC", to: "USD")?.multiplier
        }
        let live = CoinPrice(usd: 44_731, asOf: CoinFixtures.recordedAt) // 2026-12-18 04:10 UTC
        XCTAssertEqual(bitcoin(live: live, dailyDate: "2026-12-17"), 44_731)
        XCTAssertEqual(bitcoin(live: live, dailyDate: "2026-12-18"), 44_731)
        XCTAssertEqual(bitcoin(live: live, dailyDate: "2026-12-19"), 40_000)
        XCTAssertEqual(bitcoin(live: nil, dailyDate: "2026-12-17"), 40_000)
    }

    func testDailyTableRejectsZeroAndNegativeCoinPrices() throws {
        let table = CoinFixtures.dailyTable(extra: #","xrp":0,"ada":-4"#)
        let snapshot = CoinFixtures.snapshot(live: [:], daily: table)
        XCTAssertNil(snapshot.rate(from: "XRP", to: "USD"))
        XCTAssertNil(snapshot.rate(from: "ADA", to: "USD"))
    }

    // MARK: Status

    func testStatusReportsTheOldestPriceInUse() throws {
        let hourOld = CoinPrice(usd: 1, asOf: CoinFixtures.now.addingTimeInterval(-3_601))
        let fresh = CoinPrice(usd: 2, asOf: CoinFixtures.now.addingTimeInterval(-60))
        let snapshot = CoinFixtures.snapshot(live: ["USDT": hourOld, "ETH": fresh])
        let both = snapshot.coinStatus(for: ["USDT", "ETH"], now: CoinFixtures.now)
        XCTAssertEqual(both.updated, hourOld.asOf)
        XCTAssertTrue(both.isStale)
        XCTAssertTrue(both.usesCoinGecko)
        let one = snapshot.coinStatus(for: ["ETH"], now: CoinFixtures.now)
        XCTAssertEqual(one.updated, fresh.asOf)
        XCTAssertFalse(one.isStale)
    }

    func testStatusForTheDailyTableAndMissingPrices() throws {
        let status = CoinFixtures.snapshot(live: [:]).coinStatus(for: ["BTC", "TON"], now: CoinFixtures.now)
        XCTAssertFalse(status.usesCoinGecko)
        XCTAssertTrue(status.isStale)
        XCTAssertEqual(status.missing, ["TON"])
        XCTAssertNil(CoinFixtures.snapshot(live: [:], daily: nil).coinStatus(for: ["BTC"], now: CoinFixtures.now).updated)
    }
}

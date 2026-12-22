import Foundation
import XCTest
@testable import TallyEngine

/// Whether a refresh got prices, which its caller can't tell from the prices when they are the ones it knew.
final class RefreshOutcomeTests: XCTestCase {
    private var folder: URL!

    override func setUp() { folder = CoinFixtures.temporaryFolder() }
    override func tearDown() { try? FileManager.default.removeItem(at: folder) }

    // MARK: Coins

    private func coins(_ transport: ScriptedTransport, _ clock: TestClock) -> CoinPriceService {
        CoinPriceService(scheduleURL: folder.appending(path: "coin-requests.json"), now: { clock.now }, transport: { try await transport.send($0) })
    }

    func testACoinRefreshSaysWhetherARequestBroughtPrices() async throws {
        let ether = #"{"ethereum":{"usd":1427.01,"last_updated_at":1797567029}}"#
        let transport = ScriptedTransport([.init(body: CoinFixtures.coinGecko), .init(error: URLError(.timedOut)), .init(body: ether)])
        let clock = TestClock(CoinFixtures.now), service = coins(transport, clock)
        var gotPrices = try await service.refresh(for: [], isActive: true)
        XCTAssertFalse(gotPrices, "no coin")
        gotPrices = try await service.refresh(for: ["ETH"], isActive: false)
        XCTAssertFalse(gotPrices, "out of sight")
        gotPrices = try await service.refresh(for: ["ETH"], isActive: true)
        XCTAssertTrue(gotPrices)
        gotPrices = try await service.refresh(for: ["ETH"], isActive: true)
        XCTAssertFalse(gotPrices, "too soon")

        clock.advance(3600)
        do {
            try await service.refresh(for: ["ETH"], isActive: true)
            XCTFail("the request failed")
        } catch { XCTAssertEqual((error as? URLError)?.code, .timedOut) }
        gotPrices = try await service.refresh(for: ["ETH"], isActive: true)
        XCTAssertFalse(gotPrices, "it waits after a failure")

        // Only ether answers, with the price already known: nothing to see from outside, but an answer.
        let prices = await service.prices(), expiry = await service.nextExpiry()
        clock.advance(3600)
        gotPrices = try await service.refresh(for: ["ETH"], isActive: true)
        XCTAssertTrue(gotPrices)
        let after = await service.prices(), expiryAfter = await service.nextExpiry()
        XCTAssertEqual(after, prices)
        XCTAssertEqual(expiryAfter, expiry)
        let requests = await transport.requests.count
        XCTAssertEqual(requests, 3)
    }

    func testAnAnswerWithoutAUsableCoinPriceIsAFailure() async throws {
        for body in ["", "{}", #"{"ethereum":{"usd":0,"last_updated_at":1797567029}}"#] {
            let service = coins(ScriptedTransport([.init(body: body)]), TestClock(CoinFixtures.now))
            do {
                try await service.refresh(for: ["ETH"], isActive: true)
                XCTFail(body)
            } catch {}
            try? FileManager.default.removeItem(at: folder)
        }
    }

    // MARK: Gold

    private func gold(_ transport: GoldTransport, _ clock: TestClock) -> GoldPriceService {
        GoldPriceService(cacheURL: folder.appending(path: "gold-prices.json"), now: { clock.now }, sources: transport.sources())
    }

    func testAGoldRefreshSaysWhetherARequestBroughtPrices() async throws {
        let transport = GoldTransport(), clock = TestClock(GoldFixtures.now), service = gold(transport, clock)
        var gotPrices = try await service.refreshAndReport(for: [], isActive: true)
        XCTAssertFalse(gotPrices, "no gold")
        gotPrices = try await service.refreshAndReport(for: [.sjcBar], isActive: false)
        XCTAssertFalse(gotPrices, "out of sight")
        gotPrices = try await service.refreshAndReport(for: [.sjcBar], isActive: true)
        XCTAssertTrue(gotPrices)
        gotPrices = try await service.refreshAndReport(for: [.sjcBar], isActive: true)
        XCTAssertFalse(gotPrices, "still fresh")

        clock.advance(3600)
        await transport.set(board: .init(error: URLError(.timedOut)), newerBoard: .init(error: URLError(.timedOut)))
        do {
            _ = try await service.refreshAndReport(for: [.sjcBar], isActive: true)
            XCTFail("both boards failed")
        } catch { XCTAssertEqual((error as? URLError)?.code, .timedOut) }
        gotPrices = try await service.refreshAndReport(for: [.sjcBar], isActive: true)
        XCTAssertFalse(gotPrices, "it waits after a failure")

        clock.advance(3600)
        await transport.set(board: .init(body: GoldFixtures.board))
        gotPrices = try await service.refreshAndReport(for: [.sjcBar], isActive: true)
        XCTAssertTrue(gotPrices, "the same price as before is an answer too")
    }

    func testOverlappingGoldRefreshesShareTheOutcome() async throws {
        let service = gold(GoldTransport(), TestClock(GoldFixtures.now))
        async let first = service.refreshAndReport(for: [.sjcBar], isActive: true)
        async let second = service.refreshAndReport(for: [.sjcBar, .ring], isActive: true)
        let both = try await [first, second]
        XCTAssertEqual(both, [true, true])
    }
}

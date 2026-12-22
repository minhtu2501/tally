import Foundation
import XCTest
@testable import TallyEngine

final class GoldPriceTests: XCTestCase {
    private var folder: URL!

    override func setUp() { folder = GoldFixtures.temporaryFolder() }
    override func tearDown() { try? FileManager.default.removeItem(at: folder) }

    private var cacheURL: URL { folder.appending(path: "gold-prices.json") }

    private func service(_ transport: GoldTransport, now: @escaping @Sendable () -> Date = { GoldFixtures.now }) -> GoldPriceService {
        GoldPriceService(cacheURL: cacheURL, now: now, sources: transport.sources())
    }

    // MARK: Parsing

    func testReadsBarsAndRingsInDongPerLuong() throws {
        let quotes = try PNJGold.decode(Data(GoldFixtures.board.utf8), now: GoldFixtures.now)
        XCTAssertEqual(quotes, [
            GoldQuote(type: .sjcBar, product: "Vàng miếng SJC 999.9", buy: 131_500_000, sell: 135_500_000,
                      source: "PNJ", asOf: GoldFixtures.boardTime, timeKind: .board, fetched: GoldFixtures.now),
            GoldQuote(type: .ring, product: "Nhẫn Trơn PNJ 999.9", buy: 126_000_000, sell: 130_500_000,
                      source: "PNJ", asOf: GoldFixtures.boardTime, timeKind: .board, fetched: GoldFixtures.now),
        ])
    }

    func testReadsTheNewerBoardForBarsOnly() throws {
        let quotes = try PNJGoldBoard.decode(Data(GoldFixtures.newerBoard.utf8), now: GoldFixtures.now)
        XCTAssertEqual(quotes, [
            GoldQuote(type: .sjcBar, product: "Vàng miếng SJC", buy: 131_500_000, sell: 135_500_000,
                      source: "PNJ", asOf: GoldFixtures.sjcChanged, timeKind: .lastChange,
                      boardTime: GoldFixtures.boardTime, fetched: GoldFixtures.now),
        ])
    }

    func testMalformedResponsesAreErrors() {
        for body in ["", "<html>Just a moment...</html>", #"{"data":"none"}"#, #"{"data":[]}"#,
                     #"{"data":[],"updateDate":"21/12/2026 14:54:12"}"#] {
            XCTAssertThrowsError(try PNJGold.decode(Data(body.utf8), now: GoldFixtures.now), body)
        }
        for body in ["", #"{"locations":[]}"#, #"{"locations":[{"name":"TPHCM","gold_type":[]}]}"#,
                     GoldFixtures.newerBoard.replacingOccurrences(of: "135.500", with: "135,5"),
                     GoldFixtures.newerBoard.replacingOccurrences(of: "21/12/2026 07:52:19", with: "hôm nay")] {
            XCTAssertThrowsError(try PNJGoldBoard.decode(Data(body.utf8), now: GoldFixtures.now), body)
        }
    }

    func testMissingFieldsDropOnlyThatProduct() throws {
        // PNJ writes "" for a price it doesn't list.
        let noSJCPrice = GoldFixtures.board(sjcSell: #""""#)
        XCTAssertEqual(try PNJGold.decode(Data(noSJCPrice.utf8), now: GoldFixtures.now).map(\.type), [.ring])
        let noBuyPrice = GoldFixtures.board.replacingOccurrences(of: #","giamua":13150"#, with: "")
        XCTAssertEqual(try PNJGold.decode(Data(noBuyPrice.utf8), now: GoldFixtures.now).map(\.type), [.ring])
        // Without its time, nothing on the board can be dated.
        let noTime = GoldFixtures.board.replacingOccurrences(of: #","updateDate":"21/12/2026 14:54:12""#, with: "")
        XCTAssertThrowsError(try PNJGold.decode(Data(noTime.utf8), now: GoldFixtures.now))
    }

    func testImplausiblePricesAreDropped() async throws {
        // Dong per chỉ instead of thousands, a zero, a negative price, and a time in the future.
        for (sell, buy, time) in [("13550000", "13150000", "21/12/2026 14:54:12"), ("0", "0", "21/12/2026 14:54:12"),
                                  ("-13550", "13150", "21/12/2026 14:54:12"), ("13550", "13150", "23/12/2026 14:54:12"),
                                  ("13550", "13150", "32/12/2026 14:54:12")] {
            let board = GoldFixtures.board(sjcSell: sell, sjcBuy: buy, time: time)
            let (quote, _) = try await refreshed(board: .init(body: board), newerBoard: .init(status: 503))
            XCTAssertNil(quote, "\(sell) \(buy) \(time)")
        }
    }

    func testVietnamTime() {
        XCTAssertEqual(VietnamTime.parse("21/12/2026 14:54:12"), GoldFixtures.boardTime)
        XCTAssertEqual(VietnamTime.parse("1/1/2027 00:00"), Date(timeIntervalSince1970: 1_798_736_400))
        for text in ["", "2026-12-21 14:54:12", "30/02/2026 10:00:00", "21/12/2026 24:00:00", "21/13/2026 10:00:00"] {
            XCTAssertNil(VietnamTime.parse(text), text)
        }
    }

    // MARK: Service

    func testOneRequestForEveryKindWithAPlainRequest() async throws {
        let transport = GoldTransport()
        let service = service(transport)
        try await service.refresh(for: [.sjcBar], isActive: true)
        let snapshot = await service.snapshot()
        XCTAssertEqual(snapshot.quote(for: .sjcBar)?.sell, 135_500_000)
        XCTAssertEqual(snapshot.quote(for: .ring)?.buy, 126_000_000)
        let requests = await transport.requests
        XCTAssertEqual(requests.map(\.url), [PNJGold.url])
        let request = try XCTUnwrap(requests.first)
        XCTAssertEqual(request.value(forHTTPHeaderField: "User-Agent"), "CurrencyClient/1.0")
        XCTAssertFalse(request.httpShouldHandleCookies)
        XCTAssertNil(request.value(forHTTPHeaderField: "Cookie"))
        XCTAssertEqual(request.httpMethod, "GET")
    }

    func testAsksOnlyWhenActiveAndUsed() async throws {
        let transport = GoldTransport()
        let service = service(transport)
        try await service.refresh(for: [.sjcBar], isActive: false)
        try await service.refresh(for: [], isActive: true)
        let count = await transport.requests.count
        XCTAssertEqual(count, 0)
    }

    func testRefreshesAtMostEveryFiveMinutes() async throws {
        let transport = GoldTransport()
        let clock = Clock(GoldFixtures.now)
        let service = service(transport, now: { clock.now })
        try await service.refresh(for: [.sjcBar], isActive: true)
        clock.advance(4 * 60)
        try await service.refresh(for: [.ring], isActive: true)
        var count = await transport.requests.count
        XCTAssertEqual(count, 1)

        await transport.set(board: .init(body: GoldFixtures.board(sjcSell: "13600", time: "21/12/2026 15:04:00")))
        clock.advance(60)
        try await service.refresh(for: [.sjcBar], isActive: true)
        count = await transport.requests.count
        XCTAssertEqual(count, 2)
        let quote = await service.snapshot().quote(for: .sjcBar)
        XCTAssertEqual(quote?.sell, 136_000_000)
        XCTAssertEqual(quote?.fetched, clock.now)
    }

    func testFallsBackToTheNewerBoardForBars() async throws {
        let transport = GoldTransport()
        await transport.set(board: .init(status: 503))
        let service = service(transport)
        try await service.refresh(for: [.sjcBar, .ring], isActive: true)
        let snapshot = await service.snapshot()
        XCTAssertEqual(snapshot.quote(for: .sjcBar)?.asOf, GoldFixtures.sjcChanged)
        XCTAssertNil(snapshot.quote(for: .ring))
        XCTAssertEqual(snapshot.status(for: [.sjcBar, .ring], now: GoldFixtures.now).missing, ["9999 gold rings"])
        let urls = await transport.requests.map(\.url)
        XCTAssertEqual(urls, [PNJGold.url, PNJGoldBoard.url])
    }

    func testOfflineKeepsTheCachedPricesAndWaitsLonger() async throws {
        let transport = GoldTransport()
        let clock = Clock(GoldFixtures.now)
        try await service(transport, now: { clock.now }).refresh(for: [.sjcBar], isActive: true)

        // A relaunch, offline, two hours later.
        clock.advance(2 * 60 * 60)
        let offline = URLError(.notConnectedToInternet)
        await transport.set(board: .init(error: offline), newerBoard: .init(error: offline))
        let relaunched = service(transport, now: { clock.now })
        var snapshot = await relaunched.snapshot()
        XCTAssertEqual(snapshot.quote(for: .sjcBar)?.sell, 135_500_000)
        do {
            try await relaunched.refresh(for: [.sjcBar], isActive: true)
            XCTFail("The refresh should fail offline.")
        } catch {
            XCTAssertEqual((error as? URLError)?.code, .notConnectedToInternet)
        }
        snapshot = await relaunched.snapshot()
        XCTAssertEqual(snapshot.quote(for: .ring)?.buy, 126_000_000)
        let status = snapshot.status(for: [.sjcBar], now: clock.now)
        XCTAssertEqual(status.updated, GoldFixtures.now)
        XCTAssertTrue(status.isStale)
        XCTAssertEqual(status.sources, ["PNJ"])

        // The wait after a failure is longer than the usual five minutes.
        var count = await transport.requests.count
        XCTAssertEqual(count, 3)
        clock.advance(6 * 60)
        try? await relaunched.refresh(for: [.sjcBar], isActive: true)
        count = await transport.requests.count
        XCTAssertEqual(count, 3)
        clock.advance(5 * 60)
        await transport.set(board: .init(body: GoldFixtures.board))
        try await relaunched.refresh(for: [.sjcBar], isActive: true)
        count = await transport.requests.count
        XCTAssertEqual(count, 4)
    }

    func testRefusalWaitsAsLongAsAsked() async throws {
        let transport = GoldTransport()
        await transport.set(board: .init(status: 429, headers: ["Retry-After": "7200"]), newerBoard: .init(status: 429))
        let clock = Clock(GoldFixtures.now)
        let service = service(transport, now: { clock.now })
        do {
            try await service.refresh(for: [.sjcBar], isActive: true)
            XCTFail("A refusal is an error.")
        } catch {
            XCTAssertEqual((error as? HTTPFailure)?.status, 429)
        }
        clock.advance(60 * 60)
        try? await service.refresh(for: [.sjcBar], isActive: true)
        let urls = await transport.requests.map(\.url)
        XCTAssertEqual(urls, [PNJGold.url, PNJGoldBoard.url, PNJGoldBoard.url])
    }

    func testAnswersWithoutAKindKeepItsPrice() async throws {
        let transport = GoldTransport()
        let clock = Clock(GoldFixtures.now)
        let service = service(transport, now: { clock.now })
        try await service.refresh(for: [.sjcBar], isActive: true)
        await transport.set(board: .init(body: GoldFixtures.board(sjcSell: #""""#, time: "21/12/2026 15:10:00")),
                            newerBoard: .init(status: 503))
        clock.advance(10 * 60)
        do {
            try await service.refresh(for: [.sjcBar], isActive: true)
            XCTFail("Nothing brought an SJC price.")
        } catch {
            XCTAssertEqual((error as? HTTPFailure)?.status, 503)
        }
        let snapshot = await service.snapshot()
        XCTAssertEqual(snapshot.quote(for: .sjcBar)?.sell, 135_500_000)
        XCTAssertEqual(snapshot.quote(for: .sjcBar)?.fetched, GoldFixtures.now)
        XCTAssertEqual(snapshot.quote(for: .ring)?.fetched, clock.now)
    }

    /// The two boards' times mean different things, so only answers from the same board are compared by time.
    func testTheBoardThatAnswersReplacesTheOthersPrice() async throws {
        let transport = GoldTransport()
        let clock = Clock(GoldFixtures.now)
        let service = service(transport, now: { clock.now })
        func fallback(sell: String, changed: String) -> GoldTransport.Reply {
            .init(body: GoldFixtures.newerBoard.replacingOccurrences(of: "135.500", with: sell)
                .replacingOccurrences(of: "21/12/2026 07:52:19", with: changed))
        }
        func refresh(_ board: GoldTransport.Reply, _ newerBoard: GoldTransport.Reply = .init(status: 503)) async -> GoldQuote? {
            await transport.set(board: board, newerBoard: newerBoard)
            clock.advance(61 * 60)
            try? await service.refresh(for: [.sjcBar], isActive: true)
            return await service.snapshot().quote(for: .sjcBar)
        }
        // The main board's time is 14:54. The fallback's price changed at 07:52 and is what is listed now.
        var quote = await refresh(.init(body: GoldFixtures.board))
        XCTAssertEqual(quote?.sell, 135_500_000)
        quote = await refresh(.init(status: 503), fallback(sell: "136.000", changed: "21/12/2026 07:52:19"))
        XCTAssertEqual(quote?.sell, 136_000_000)
        XCTAssertEqual(quote?.asOf, GoldFixtures.sjcChanged)
        XCTAssertEqual(quote?.fetched, clock.now)
        // An older answer from the fallback does not replace its newer one.
        quote = await refresh(.init(status: 503), fallback(sell: "134.000", changed: "20/12/2026 09:00:00"))
        XCTAssertEqual(quote?.sell, 136_000_000)
        // The main board answers again, with its own time.
        quote = await refresh(.init(body: GoldFixtures.board(time: "21/12/2026 07:00:00")))
        XCTAssertEqual(quote?.sell, 135_500_000)
    }

    /// The board answered, but a note with only rings got nothing it asked for.
    func testARefreshWithoutTheNeededKindFails() async throws {
        let transport = GoldTransport()
        await transport.set(board: .init(body: GoldFixtures.board.replacingOccurrences(of: "N24K", with: "N24")))
        let service = service(transport)
        do {
            try await service.refresh(for: [.ring], isActive: true)
            XCTFail("No ring price came.")
        } catch {
            XCTAssertEqual(error.localizedDescription, "The price board lists no usable price.")
        }
        // Nothing is asked while the board waits, so there is nothing to report.
        try await service.refresh(for: [.ring], isActive: true)
        let count = await transport.requests.count
        XCTAssertEqual(count, 1)
    }

    func testRingsDoNotAskTheFallback() async throws {
        let transport = GoldTransport()
        await transport.set(board: .init(status: 503))
        try? await service(transport).refresh(for: [.ring], isActive: true)
        let urls = await transport.requests.map(\.url)
        XCTAssertEqual(urls, [PNJGold.url])
    }

    func testOlderAnswerDoesNotReplaceANewerPrice() async throws {
        let transport = GoldTransport()
        let clock = Clock(GoldFixtures.now)
        let service = service(transport, now: { clock.now })
        try await service.refresh(for: [.sjcBar], isActive: true)
        await transport.set(board: .init(body: GoldFixtures.board(sjcSell: "13000", time: "20/12/2026 14:54:12")))
        clock.advance(10 * 60)
        try await service.refresh(for: [.sjcBar], isActive: true)
        let sell = await service.snapshot().quote(for: .sjcBar)?.sell
        XCTAssertEqual(sell, 135_500_000)
    }

    func testABoardSilentForAMonthIsNotUsed() async throws {
        let transport = GoldTransport()
        await transport.set(board: .init(body: GoldFixtures.board(time: "17/07/2026 10:47:00")), newerBoard: .init(status: 503))
        let service = service(transport)
        do {
            try await service.refresh(for: [.sjcBar], isActive: true)
            XCTFail("A stale board has nothing usable.")
        } catch {}
        let snapshot = await service.snapshot()
        XCTAssertNil(snapshot.quote(for: .sjcBar))
    }

    // MARK: Which board, and which rows

    /// The SJC price after one refresh for SJC bars, and the boards asked.
    private func refreshed(
        board: GoldTransport.Reply, newerBoard: GoldTransport.Reply = .init(body: GoldFixtures.newerBoard),
        rates: ExchangeRateSnapshot? = nil
    ) async throws -> (quote: GoldQuote?, requests: [URL?]) {
        let transport = GoldTransport()
        await transport.set(board: board, newerBoard: newerBoard)
        let service = GoldPriceService(cacheURL: folder.appending(path: "\(UUID()).json"), now: { GoldFixtures.now }, sources: transport.sources())
        try? await service.refresh(for: [.sjcBar], isActive: true, rates: rates)
        return (await service.snapshot().quote(for: .sjcBar), await transport.requests.map(\.url))
    }

    func testTheFallbackSuppliesWhatTheFirstBoardCannot() async throws {
        let withoutSJC = GoldFixtures.board.replacingOccurrences(of: #""masp":"SJC""#, with: #""masp":"SJC2""#)
        for (name, board) in [
            ("refuses", GoldTransport.Reply(status: 503)),
            ("times out", .init(error: URLError(.timedOut))),
            ("is too old", .init(body: GoldFixtures.board(time: "01/10/2026 15:00"))),
            ("has no SJC row", .init(body: withoutSJC)),
            ("has an SJC row without a price", .init(body: GoldFixtures.board(sjcSell: #""""#))),
        ] {
            let (quote, requests) = try await refreshed(board: board)
            XCTAssertEqual(requests, [PNJGold.url, PNJGoldBoard.url], name)
            XCTAssertEqual(quote?.sell, 135_500_000, name)
            XCTAssertEqual(quote?.asOf, GoldFixtures.sjcChanged, name)
        }
    }

    func testTheFirstBoardWinsWhenItsPriceIsUsable() async throws {
        let other = GoldFixtures.newerBoard.replacingOccurrences(of: "135.500", with: "134.000")
        let (quote, requests) = try await refreshed(board: .init(body: GoldFixtures.board), newerBoard: .init(body: other))
        XCTAssertEqual(requests, [PNJGold.url])
        XCTAssertEqual(quote?.sell, 135_500_000)
    }

    func testTooOldMeansTheSameForBothBoards() async throws {
        func fallback(updated: String, changed: String) -> GoldTransport.Reply {
            .init(body: GoldFixtures.newerBoard.replacingOccurrences(of: "21/12/2026 14:54:12", with: updated)
                .replacingOccurrences(of: "21/12/2026 07:52:19", with: changed))
        }
        for (time, isUsable) in [("22/11/2026 15:00:00", true), ("20/11/2026 15:00:00", false)] {
            let first = try await refreshed(board: .init(body: GoldFixtures.board(time: time)), newerBoard: .init(status: 503))
            XCTAssertEqual(first.quote != nil, isUsable, time)
            let second = try await refreshed(board: .init(status: 503), newerBoard: fallback(updated: time, changed: time))
            XCTAssertEqual(second.quote != nil, isUsable, time)
        }
        // A price may stay the same for longer than that, and the board's time may be missing.
        for updated in ["21/12/2026 14:54:12", "hôm nay"] {
            let unchanged = try await refreshed(board: .init(status: 503), newerBoard: fallback(updated: updated, changed: "20/10/2026 09:00:00"))
            XCTAssertEqual(unchanged.quote?.sell, 135_500_000, updated)
        }
        let withoutText = GoldFixtures.newerBoard.replacingOccurrences(of: #""Giá vàng ngày:  21/12/2026 14:54:12""#, with: "7")
        let odd = try await refreshed(board: .init(status: 503), newerBoard: .init(body: withoutText))
        XCTAssertEqual(odd.quote?.sell, 135_500_000)
    }

    /// Rows that cannot be right, as SJC's `giaban` and `giamua` in thousands of dong per chỉ.
    private static let badRows: [(name: String, sell: String, buy: String)] = [
        ("buys above its selling price", "11500", "13200"),
        ("has a far too wide spread", "13550", "10000"),
        ("is ten times too high", "135500", "131500"),
        ("is ten times too low", "1355", "1315"),
        ("is ten times too high on one side", "135500", "13150"),
    ]

    func testRowsThatCannotBeRightAreNoPrice() async throws {
        for (name, sell, buy) in Self.badRows {
            let bad = GoldTransport.Reply(body: GoldFixtures.board(sjcSell: sell, sjcBuy: buy))
            let (quote, requests) = try await refreshed(board: bad)
            XCTAssertEqual(quote?.sell, 135_500_000, name)
            XCTAssertEqual(quote?.asOf, GoldFixtures.sjcChanged, name)
            XCTAssertEqual(requests.count, 2, name)
            let alone = try await refreshed(board: bad, newerBoard: .init(status: 503))
            XCTAssertNil(alone.quote, name)
        }
        for (sell, buy) in [("115.000", "132.000"), ("135.500", "100.000"), ("1.355.000", "1.315.000"), ("13.550", "13.150")] {
            let bad = GoldFixtures.newerBoard.replacingOccurrences(of: "135.500", with: sell).replacingOccurrences(of: "131.500", with: buy)
            let (quote, _) = try await refreshed(board: .init(status: 503), newerBoard: .init(body: bad))
            XCTAssertNil(quote, sell)
        }
    }

    func testARowListedTwiceWithDifferentPricesIsNoPrice() async throws {
        func twice(_ first: String) -> GoldTransport.Reply {
            .init(body: GoldFixtures.board.replacingOccurrences(of: #"{"data":["#, with: #"{"data":["# + first + ","))
        }
        let other = twice(#"{"masp":"SJC","tensp":"Vàng miếng khác","giaban":13900,"giamua":13500}"#)
        let conflicting = try await refreshed(board: other, newerBoard: .init(status: 503))
        XCTAssertNil(conflicting.quote)
        let same = twice(#"{"masp":"SJC","tensp":"Vàng miếng SJC 999.9","giaban":13550,"giamua":13150}"#)
        let agreeing = try await refreshed(board: same, newerBoard: .init(status: 503))
        XCTAssertEqual(agreeing.quote?.sell, 135_500_000)

        let row = #"{"name":"SJC","gia_ban":"139.000","gia_mua":"135.000","updated_at":"21/12/2026 07:52:19","note":""},"#
        let fallback = GoldFixtures.newerBoard.replacingOccurrences(of: #"{"name":"SJC""#, with: row + #"{"name":"SJC""#)
        let second = try await refreshed(board: .init(status: 503), newerBoard: .init(body: fallback))
        XCTAssertNil(second.quote)
    }

    /// The currency table with world gold at a price in dong per lượng.
    private func rates(world: Decimal, asOf date: String = "2026-12-20") throws -> ExchangeRateSnapshot {
        let ounce = world * Decimal(string: "31.1034768")! / Decimal(string: "37.5")!
        let payload = #"{"date":"\#(date)","usd":{"usd":1,"vnd":26000,"xau":\#(26000 / ounce)}}"#
        return ExchangeRateSnapshot(table: try CurrencyRateService.decode(Data(payload.utf8)), source: .cache)
    }

    func testWorldGoldTellsAMistakenUnitFromAMarketMove() async throws {
        // Real prices on 2026-12-21: world gold was about 115,000,000 ₫ per lượng.
        let today = try rates(world: 115_000_000)
        for (sell, buy, isUsable) in [("13550", "13150", true), ("20000", "19400", true), ("7000", "6800", true),
                                      ("135500", "131500", false), ("1355", "1315", false)] {
            let (quote, _) = try await refreshed(board: .init(body: GoldFixtures.board(sjcSell: sell, sjcBuy: buy)),
                                                 newerBoard: .init(status: 503), rates: today)
            XCTAssertEqual(quote != nil, isUsable, sell)
        }
        // Gold may one day cost more than the range Tally uses without a reference, or less.
        for (world, sell, buy) in [(Decimal(1_000_000_000), "118000", "114500"), (20_000_000, "2350", "2280")] {
            let board = GoldTransport.Reply(body: GoldFixtures.board(sjcSell: sell, sjcBuy: buy))
            let compared = try await refreshed(board: board, newerBoard: .init(status: 503), rates: rates(world: world))
            XCTAssertNotNil(compared.quote, sell)
            let alone = try await refreshed(board: board, newerBoard: .init(status: 503))
            XCTAssertNil(alone.quote, sell)
            // A table over a week old, or dated after tomorrow, says nothing about today's price.
            for (date, isUsable) in [("2026-12-14", true), ("2026-12-13", false), ("2026-12-22", true), ("2026-12-23", false)] {
                let old = try await refreshed(board: board, newerBoard: .init(status: 503), rates: rates(world: world, asOf: date))
                XCTAssertEqual(old.quote != nil, isUsable, "\(sell) \(date)")
            }
        }
    }

    func testACurrencyTableFromAnotherTimeDoesNotRejectTodaysPrice() async throws {
        for date in ["2026-12-01", "2027-01-20"] {
            let (quote, _) = try await refreshed(board: .init(body: GoldFixtures.board), rates: rates(world: 65_000_000, asOf: date))
            XCTAssertEqual(quote?.sell, 135_500_000, date)
            XCTAssertEqual(quote?.timeKind, .board, date)
        }
    }

    /// The last price is never a reason to reject the next one.
    func testAUsablePriceReplacesTheLastOneHoweverFarApart() async throws {
        for (last, next, days, world) in [
            // Gold rose a lot while Tally was not used, and world gold agrees.
            (("9000", "8800"), ("18500", "18000"), 20.0, Decimal(170_000_000) as Decimal?),
            // A wrong first price that nothing could contradict.
            (("45000", "44000"), ("13550", "13150"), 0.01, nil),
        ] {
            let transport = GoldTransport()
            let clock = Clock(GoldFixtures.now)
            let service = GoldPriceService(cacheURL: folder.appending(path: "\(UUID()).json"), now: { clock.now }, sources: transport.sources())
            await transport.set(board: .init(body: GoldFixtures.board(sjcSell: last.0, sjcBuy: last.1)), newerBoard: .init(status: 503))
            try await service.refresh(for: [.sjcBar], isActive: true)
            clock.advance(days * 24 * 60 * 60)
            let time = days > 1 ? "10/01/2027 14:00:00" : "21/12/2026 15:10:00"
            await transport.set(board: .init(body: GoldFixtures.board(sjcSell: next.0, sjcBuy: next.1, time: time)))
            try? await service.refresh(for: [.sjcBar], isActive: true, rates: world.map { try rates(world: $0, asOf: "2027-01-10") })
            let quote = await service.snapshot().quote(for: .sjcBar)
            XCTAssertEqual(quote?.sell, Decimal(string: next.0)! * 10_000)
        }
    }

    func testTheFallbackIsReadForHoChiMinhCityOnly() async throws {
        let hanoi = GoldFixtures.newerBoard.replacingOccurrences(of: "TPHCM", with: "Hà Nội").replacingOccurrences(of: "135.500", with: "137.500")
        let (quote, _) = try await refreshed(board: .init(status: 503), newerBoard: .init(body: hanoi))
        XCTAssertNil(quote)

        // The city may be anywhere in the list.
        let hanoiLocation = #"{"name":"Hà Nội","gold_type":[{"name":"SJC","gia_ban":"137.500","gia_mua":"133.500","updated_at":"21/12/2026 07:52:19"}]},"#
        let both = GoldFixtures.newerBoard.replacingOccurrences(of: #""locations":["#, with: #""locations":["# + hanoiLocation)
        let city = try await refreshed(board: .init(status: 503), newerBoard: .init(body: both))
        XCTAssertEqual(city.quote?.sell, 135_500_000)
    }

    func testARejectedRowKeepsTheCachedPrice() async throws {
        let transport = GoldTransport()
        let clock = Clock(GoldFixtures.now)
        let service = service(transport, now: { clock.now })
        try await service.refresh(for: [.sjcBar], isActive: true)
        clock.advance(10 * 60)
        await transport.set(board: .init(body: GoldFixtures.board(sjcSell: "135500", sjcBuy: "131500", time: "21/12/2026 15:09:00")),
                            newerBoard: .init(status: 503))
        try? await service.refresh(for: [.sjcBar], isActive: true)
        let quote = await service.snapshot().quote(for: .sjcBar)
        XCTAssertEqual(quote?.sell, 135_500_000)
        XCTAssertEqual(quote?.fetched, GoldFixtures.now)
        XCTAssertFalse(try String(contentsOf: cacheURL, encoding: .utf8).contains("1355000000"))
    }

    // MARK: Waiting

    func testEachBoardKeepsItsOwnWait() async throws {
        let transport = GoldTransport()
        await transport.set(board: .init(status: 429, headers: ["Retry-After": "1800"]))
        let clock = Clock(GoldFixtures.now)
        let first = service(transport, now: { clock.now })
        try await first.refresh(for: [.sjcBar], isActive: true)
        // The wait outlives a relaunch, and the fallback's success.
        let service = service(transport, now: { clock.now })
        clock.advance(301)
        try await service.refresh(for: [.sjcBar], isActive: true)
        var urls = await transport.requests.map(\.url)
        XCTAssertEqual(urls, [PNJGold.url, PNJGoldBoard.url, PNJGoldBoard.url])
        clock.advance(1500)
        await transport.set(board: .init(body: GoldFixtures.board))
        try await service.refresh(for: [.sjcBar], isActive: true)
        urls = await transport.requests.map(\.url)
        XCTAssertEqual(urls.dropFirst(3), [PNJGold.url])
    }

    /// `Retry-After` can be a date instead of seconds.
    func testRefusalWaitsUntilTheDateItNames() async throws {
        let transport = GoldTransport()
        await transport.set(board: .init(status: 429, headers: ["Retry-After": "Mon, 21 Dec 2026 08:30:00 GMT"]))
        let clock = Clock(GoldFixtures.now)
        let service = service(transport, now: { clock.now })
        try await service.refresh(for: [.sjcBar], isActive: true)
        clock.advance(29 * 60)
        try await service.refresh(for: [.sjcBar], isActive: true)
        var urls = await transport.requests.map(\.url)
        XCTAssertEqual(urls, [PNJGold.url, PNJGoldBoard.url, PNJGoldBoard.url])
        clock.advance(6 * 60)
        try await service.refresh(for: [.sjcBar], isActive: true)
        urls = await transport.requests.map(\.url)
        XCTAssertEqual(urls.dropFirst(3).first, PNJGold.url)
    }

    /// A longer wait is cut to a day, which then lasts the whole day, also after a relaunch.
    func testTheLongestWaitIsAWholeDay() async throws {
        for wait in ["172800", "Fri, 25 Dec 2026 08:00:00 GMT"] {
            let cache = folder.appending(path: "\(UUID()).json")
            let transport = GoldTransport()
            await transport.set(board: .init(status: 429, headers: ["Retry-After": wait]))
            let clock = Clock(GoldFixtures.now)
            for (seconds, count) in [(0.0, 1), (1, 1), (60 * 60, 1), (23 * 60 * 60 - 2, 1), (1, 2)] {
                clock.advance(seconds)
                try? await GoldPriceService(cacheURL: cache, now: { clock.now }, sources: transport.sources()).refresh(for: [.ring], isActive: true)
                let asked = await transport.requests.count
                XCTAssertEqual(asked, count, "\(wait) after \(seconds)")
            }
        }
    }

    func testWhenBothFailEachWaitCounts() async throws {
        let transport = GoldTransport()
        await transport.set(board: .init(status: 500), newerBoard: .init(status: 429, headers: ["Retry-After": "3600"]))
        let clock = Clock(GoldFixtures.now)
        let service = service(transport, now: { clock.now })
        try? await service.refresh(for: [.sjcBar], isActive: true)
        clock.advance(11 * 60)
        try? await service.refresh(for: [.sjcBar], isActive: true)
        clock.advance(48 * 60)
        try? await service.refresh(for: [.sjcBar], isActive: true)
        var urls = await transport.requests.map(\.url)
        XCTAssertEqual(urls, [PNJGold.url, PNJGoldBoard.url, PNJGold.url, PNJGold.url])
        clock.advance(2 * 60)
        try? await service.refresh(for: [.sjcBar], isActive: true)
        urls = await transport.requests.map(\.url)
        XCTAssertEqual(urls.last, PNJGoldBoard.url)
    }

    func testOverlappingRefreshesShareOneRound() async throws {
        let transport = GoldTransport()
        await transport.set(board: .init(status: 429, headers: ["Retry-After": "1800"]))
        let service = service(transport)
        async let first: () = service.refresh(for: [.sjcBar], isActive: true)
        async let second: () = service.refresh(for: [.sjcBar, .ring], isActive: true)
        _ = try await (first, second)
        let urls = await transport.requests.map(\.url)
        XCTAssertEqual(urls, [PNJGold.url, PNJGoldBoard.url])
    }

    func testCorruptCacheStartsEmpty() async throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // Not JSON, cut short, and quotes in another shape.
        for text in ["", "not json", #"{"quotes":{"SJC":{"type":"SJC""#, #"{"quotes":{"SJC":{"type":"SJC","sell":135500000}},"schedule":{"failures":0}}"#] {
            try Data(text.utf8).write(to: cacheURL)
            let service = service(GoldTransport())
            var snapshot = await service.snapshot()
            XCTAssertEqual(snapshot, GoldSnapshot(), text)
            try await service.refresh(for: [.sjcBar], isActive: true)
            snapshot = await service.snapshot()
            XCTAssertEqual(snapshot.quote(for: .sjcBar)?.sell, 135_500_000, text)
        }
    }

    // MARK: Freshness

    func testStatusSaysWhenTheListingItselfIsOld() async throws {
        func status(board: GoldTransport.Reply, newerBoard: GoldTransport.Reply = .init(status: 503)) async throws -> GoldPriceStatus {
            let (quote, _) = try await refreshed(board: board, newerBoard: newerBoard)
            var snapshot = GoldSnapshot()
            snapshot.quotes[.sjcBar] = quote
            return snapshot.status(for: [.sjcBar], now: GoldFixtures.now)
        }
        let fresh = try await status(board: .init(body: GoldFixtures.board))
        XCTAssertNil(fresh.oldListing)
        let old = try await status(board: .init(body: GoldFixtures.board(time: "24/11/2026 15:00")))
        XCTAssertEqual(old.updated, GoldFixtures.now)
        XCTAssertFalse(old.isStale)
        XCTAssertEqual(old.oldListing, .init(timeKind: .board, days: 27))
        let unchanged = GoldFixtures.newerBoard.replacingOccurrences(of: "21/12/2026 07:52:19", with: "19/12/2026 14:00:00")
        let fallback = try await status(board: .init(status: 503), newerBoard: .init(body: unchanged))
        XCTAssertEqual(fallback.oldListing, .init(timeKind: .lastChange, days: 2))
        // The fallback's board can be old too, which matters more than its price's last change.
        let oldFallback = GoldFixtures.newerBoard.replacingOccurrences(of: "21/12/2026 14:54:12", with: "19/12/2026 14:00:00")
            .replacingOccurrences(of: "21/12/2026 07:52:19", with: "18/12/2026 14:00:00")
        let oldBoard = try await status(board: .init(status: 503), newerBoard: .init(body: oldFallback))
        XCTAssertEqual(oldBoard.oldListing, .init(timeKind: .board, days: 2))

        // An old board matters more than a price that has not changed for longer.
        func quote(_ type: GoldType, _ timeKind: GoldQuote.TimeKind, days: Double) -> GoldQuote {
            GoldQuote(type: type, product: "", buy: 1, sell: 1, source: "PNJ",
                      asOf: GoldFixtures.now.addingTimeInterval(-days * 24 * 60 * 60), timeKind: timeKind, fetched: GoldFixtures.now)
        }
        var mixed = GoldSnapshot()
        mixed.quotes = [.sjcBar: quote(.sjcBar, .lastChange, days: 3), .ring: quote(.ring, .board, days: 2)]
        XCTAssertEqual(mixed.status(for: [.sjcBar, .ring], now: GoldFixtures.now).oldListing, .init(timeKind: .board, days: 2))
        // A board updated today has no age to show.
        mixed.quotes[.ring] = quote(.ring, .board, days: 0.5)
        XCTAssertEqual(mixed.status(for: [.sjcBar, .ring], now: GoldFixtures.now).oldListing, .init(timeKind: .lastChange, days: 3))
    }

    func testStatusWithoutPrices() {
        let status = GoldSnapshot().status(for: [.ring, .sjcBar], now: GoldFixtures.now)
        XCTAssertNil(status.updated)
        XCTAssertFalse(status.isStale)
        XCTAssertEqual(status.missing, ["SJC gold bars", "9999 gold rings"])
        XCTAssertEqual(status.sources, ["PNJ"])
    }
}

/// A clock that tests move forward by hand.
private final class Clock: @unchecked Sendable {
    private let lock = NSLock()
    private var current: Date

    init(_ start: Date) { current = start }

    var now: Date { lock.withLock { current } }
    func advance(_ seconds: TimeInterval) { lock.withLock { current += seconds } }
}

import Foundation
import XCTest
@testable import TallyEngine

/// The daily USD table and its two sources. "Today" is 2026-12-18 04:30 UTC.
final class CurrencyRateTests: XCTestCase {
    private var folder: URL!
    private let clock = TestClock(CoinFixtures.now)
    private var cache: URL { folder.appending(path: "exchange-rates.json") }

    override func setUp() { folder = CoinFixtures.temporaryFolder() }
    override func tearDown() { try? FileManager.default.removeItem(at: folder) }

    private func service(_ transport: ScriptedTransport) -> CurrencyRateService {
        CurrencyRateService(cacheURL: cache, now: { [clock] in clock.now }, transport: { try await transport.send($0) })
    }

    private func table(_ date: String) -> ScriptedTransport.Reply { .init(body: CoinFixtures.dailyTable(date: date)) }

    private func day(_ service: CurrencyRateService) async -> String? {
        await service.snapshot().rate(from: "USD", to: "VND").map { $0.asOf.formatted(.iso8601.year().month().day()) }
    }

    func testTheNewerOfTwoSourcesWins() async throws {
        let today = "2026-12-18", yesterday = "2026-12-17", older = "2026-12-16"
        for (first, second, asked, expected) in [
            (table(yesterday), table(today), 2, today),
            (table(today), table(yesterday), 1, today),
            (table(yesterday), table(older), 2, yesterday),
            (table(yesterday), .init(status: 500), 2, yesterday),
            (.init(status: 500), table(today), 2, today),
            (.init(body: "{"), table(yesterday), 2, yesterday),
        ] {
            try? FileManager.default.removeItem(at: folder)
            let transport = ScriptedTransport([first, second])
            let service = service(transport)
            try await service.refresh()
            let hosts = await transport.requests.map { $0.url!.host()! }
            XCTAssertEqual(hosts, Array(["cdn.jsdelivr.net", "latest.currency-api.pages.dev"].prefix(asked)))
            let shown = await day(service), kept = await day(self.service(ScriptedTransport([])))
            XCTAssertEqual(shown, expected)
            XCTAssertEqual(kept, expected, "The newer table must be the one on disk")
        }
    }

    func testACurrentTableIsLeftAloneForHours() async throws {
        let transport = ScriptedTransport([table("2026-12-18"), table("2026-12-18")])
        let service = service(transport)
        var needed = await service.needsRefresh()
        XCTAssertTrue(needed, "There is no table yet")
        try await service.refresh()
        for (hours, expected) in [(1.0, false), (10, false), (1, true)] {
            clock.advance(hours * 3600)
            needed = await service.needsRefresh()
            XCTAssertEqual(needed, expected, "\(clock.now)")
        }
        try await service.refresh()
        clock.advance(3600) // 17:30 UTC
        needed = await service.needsRefresh()
        XCTAssertFalse(needed)
        clock.advance(7 * 3600) // past midnight UTC, so the table is yesterday's
        needed = await service.needsRefresh()
        XCTAssertTrue(needed)
    }

    func testAnOlderTableIsCheckedHourly() async throws {
        let service = service(ScriptedTransport([table("2026-12-17"), table("2026-12-17")]))
        try await service.refresh()
        clock.advance(3599)
        var needed = await service.needsRefresh()
        XCTAssertFalse(needed)
        clock.advance(1)
        needed = await service.needsRefresh()
        XCTAssertTrue(needed)
    }

    func testTheTableOnDiskKeepsItsAge() async throws {
        try await service(ScriptedTransport([table("2026-12-18")])).refresh()
        for (age, expected) in [(3600.0, false), (13 * 3600, true)] {
            try FileManager.default.setAttributes([.modificationDate: clock.now.addingTimeInterval(-age)], ofItemAtPath: cache.path)
            let needed = await service(ScriptedTransport([])).needsRefresh()
            XCTAssertEqual(needed, expected)
        }
    }

    func testFailuresWaitLongerEachTime() async throws {
        let service = service(ScriptedTransport([]))
        for minutes in [10.0, 20, 40, 60, 60] {
            do {
                try await service.refresh()
                XCTFail("Expected a failure")
            } catch {}
            clock.advance(minutes * 60 - 1)
            var needed = await service.needsRefresh()
            XCTAssertFalse(needed, "\(minutes)")
            clock.advance(1)
            needed = await service.needsRefresh()
            XCTAssertTrue(needed, "\(minutes)")
        }
    }
}

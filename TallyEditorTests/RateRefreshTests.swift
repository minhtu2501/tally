import AppKit
import TallyEngine
import XCTest

/// The app keeps its rates current while it only sits in the menu bar. Nothing here uses the network.
@MainActor
final class RateRefreshTests: XCTestCase {
    private let feed = Feed(day: "2026-12-18", now: "2026-12-18T04:30:00Z")
    private let wakes = NotificationCenter()
    private var folder: URL!
    private var suite: String!
    private var workspace: TallyWorkspace!

    override func setUp() async throws {
        folder = FileManager.default.temporaryDirectory.appending(path: "TallyRates-\(UUID().uuidString)")
        suite = "RateRefreshTests-\(UUID().uuidString)"
        let feed = feed
        workspace = TallyWorkspace(
            root: folder, defaults: try XCTUnwrap(UserDefaults(suiteName: suite)),
            currencyRates: CurrencyRateService(
                cacheURL: folder.appending(path: "exchange-rates.json"), now: { feed.now }, transport: { try feed.send($0) }
            )
        )
        await workspace.checkRates()
        XCTAssertEqual(feed.requests, 1)
        XCTAssertEqual(shownDay, "2026-12-18")
    }

    override func tearDown() async throws {
        workspace = nil
        try? FileManager.default.removeItem(at: folder)
        UserDefaults().removePersistentDomain(forName: suite)
    }

    private var shownDay: String? { workspace.rateSummary?.date?.formatted(.iso8601.year().month().day()) }

    func testTheTimerDownloadsOnlyWhenANewDayBegins() {
        workspace.keepRatesCurrent(every: .milliseconds(5), afterWake: .zero, notifications: wakes)
        let checks = feed.clockReads
        waitUntil("several checks") { feed.clockReads > checks + 10 }
        XCTAssertEqual(feed.requests, 1, "Today's table is already here")

        feed.move(day: "2026-12-19", now: "2026-12-19T01:00:00Z")
        waitUntil("the new table") { shownDay == "2026-12-19" }
        XCTAssertEqual(feed.requests, 2)
    }

    func testWakingDownloadsOnlyWhenTheTableIsOld() {
        workspace.keepRatesCurrent(every: .seconds(3600), afterWake: .zero, notifications: wakes)
        let checks = feed.clockReads
        wakes.post(name: NSWorkspace.didWakeNotification, object: nil)
        waitUntil("the check") { feed.clockReads > checks }
        XCTAssertEqual(feed.requests, 1)

        feed.move(day: "2026-12-19", now: "2026-12-19T01:00:00Z")
        wakes.post(name: NSWorkspace.didWakeNotification, object: nil)
        waitUntil("the new table") { shownDay == "2026-12-19" }
        XCTAssertEqual(feed.requests, 2)
    }
}

/// Both sources, with the same table, and the clock the service reads.
private final class Feed: @unchecked Sendable {
    private let lock = NSLock()
    private var day: String
    private var date: Date
    private var sent = 0
    private var reads = 0

    init(day: String, now: String) {
        self.day = day
        date = try! Date(now, strategy: .iso8601)
    }

    var requests: Int { lock.withLock { sent } }
    /// Every check reads the clock, so this shows that one ran.
    var clockReads: Int { lock.withLock { reads } }
    var now: Date {
        lock.withLock {
            reads += 1
            return date
        }
    }

    func move(day: String, now: String) {
        lock.withLock {
            self.day = day
            date = try! Date(now, strategy: .iso8601)
        }
    }

    func send(_ request: URLRequest) throws -> (Data, URLResponse) {
        lock.withLock {
            sent += 1
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (Data(#"{"date":"\#(day)","usd":{"usd":1,"vnd":26000,"eur":0.9}}"#.utf8), response)
        }
    }
}

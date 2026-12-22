import AppKit
import SwiftUI
import TallyEngine
import Vision
import XCTest

/// What the workspace tells the footer: which results on screen the statuses speak for, when they grow old,
/// and what became of the last refresh. The editors and footers are real; the prices are invented.
@MainActor
final class MarketStatusWorkspaceTests: XCTestCase {
    private var stage: MarketStage!

    override func setUp() async throws { stage = try MarketStage() }
    override func tearDown() async throws { stage.tearDown() }

    // MARK: CoinGecko's credit

    /// Whether `result` is on screen, after checking that the footer's credit, the popover's coin line and
    /// the credit in it are there exactly when it is. For notes whose coin has a price.
    private func coinsMatchResult(_ result: String, on surface: TallyWorkspace.Surface, in window: NSWindow, line: UInt = #line) -> Bool {
        let isShown = stage.shows(result, in: window), status = stage.workspace.marketStatus(on: surface)
        let row = status.rows.first { $0.source == .coins }
        XCTAssertEqual(status.showsCoinGeckoCredit, isShown, "\(surface): the footer's credit", line: line)
        XCTAssertEqual(row != nil, isShown, "\(surface): the popover's coin line", line: line)
        XCTAssertEqual(row?.showsCoinGeckoCredit ?? false, isShown, "\(surface): the popover's credit", line: line)
        XCTAssertEqual(status.coinHint == nil, isShown, "\(surface): when coins load", line: line)
        return isShown
    }

    func testTheCreditAndTheCoinLineComeAndGoWithTheResultOnScreen() async throws {
        let workspace = try await stage.open("1 + 1\n2 ETH to USD")
        for surface in TallyWorkspace.Surface.allCases {
            let window = stage.show(surface)
            workspace.checkMarketPrices()
            try await waitUntil("the CoinGecko price") { self.stage.shows("8,000", in: window) }
            XCTAssertTrue(coinsMatchResult("8,000", on: surface, in: window))
            XCTAssertEqual(workspace.marketStatus(on: surface).rows[1].title.hasPrefix("Coin prices · "), true)

            try stage.type("1 + 1", in: window)
            try await waitUntil("the shorter note") { self.stage.hasPublished(in: window) }
            XCTAssertFalse(coinsMatchResult("8,000", on: surface, in: window))
            XCTAssertFalse(try stage.footerText(of: window, surface).contains("CoinGecko"))

            // The price is still known, so the result is back long before the note is next looked at for coins,
            // and the coin line doesn't wait for that either.
            try stage.type("1 + 1\n2 ETH to USD", in: window)
            try await waitUntil("the result") { self.coinsMatchResult("8,000", on: surface, in: window) }
            XCTAssertTrue(try stage.footerText(of: window, surface).contains("CoinGecko"), "\(surface)")
        }
        XCTAssertEqual(stage.market.requests("coins"), 1, "the credit asked for nothing")
    }

    func testTheCreditFollowsTheOpenNote() async throws {
        let workspace = try await stage.open("2 ETH to USD")
        let coins = try XCTUnwrap(workspace.library.selectedID)
        let windows = TallyWorkspace.Surface.allCases.map { ($0, stage.show($0)) }
        workspace.checkMarketPrices()
        try await waitUntil("the CoinGecko price") { windows.allSatisfy { self.stage.shows("8,000", in: $0.1) } }

        func bothShow(_ result: String) -> Bool {
            windows.map { coinsMatchResult(result, on: $0, in: $1) } == [true, true]
        }

        let plain = workspace.library.create(title: "Plain", text: "1 + 1")
        for (surface, window) in windows { XCTAssertFalse(coinsMatchResult("8,000", on: surface, in: window)) }
        try await waitUntil("the plain note") { windows.allSatisfy { self.stage.shows("2", in: $0.1) } }

        // The window keeps the editors of the notes it has shown, so the credit is back in the same turn. The
        // quick notepad makes a new one, and the credit comes with its result.
        workspace.library.select(coins)
        XCTAssertTrue(workspace.marketStatus(on: .workspace).showsCoinGeckoCredit)
        try await waitUntil("the coin note") { bothShow("8,000") }

        // A note that was never open gets both at once.
        workspace.library.select(plain.id)
        workspace.library.create(title: "More", text: "3 ETH to USD")
        try await waitUntil("the new note") { bothShow("12,000") }
    }

    // MARK: Lines without a result

    func testALineWithoutAResultSpeaksForNothing() async throws {
        let workspace = try await stage.open("2 ETH to USD\n1 $AAPL")
        for surface in TallyWorkspace.Surface.allCases {
            let window = stage.show(surface)
            workspace.checkMarketPrices()
            try await waitUntil("the prices") { self.stage.shows("8,000", in: window) && self.stage.shows("200", in: window) }
            func type(_ note: String) async throws -> MarketStatusSummary {
                try stage.type(note, in: window)
                try await waitUntil(note) { self.stage.hasPublished(in: window) }
                return workspace.marketStatus(on: surface)
            }

            // Both rates were looked up, but the only results are 3 and the price of a share.
            var status = try await type("(1 GBP to USD) + 5 kg\n1 + 2")
            XCTAssertTrue(stage.shows("3", in: window))
            XCTAssertEqual(status.summary, "Currency rates are current", "\(surface)")
            XCTAssertEqual(status.symbol, MarketStatusSummary.calmSymbol)
            XCTAssertEqual(status.rows.map(\.source), [.rates])
            status = try await type("(2 ETH to USD) + 5 kg\n1 $AAPL")
            XCTAssertTrue(stage.shows("200", in: window))
            XCTAssertFalse(status.showsCoinGeckoCredit, "\(surface)")
            XCTAssertEqual(status.rows.map(\.source), [.rates, .stocks])
            XCTAssertFalse(try stage.footerText(of: window, surface).contains("CoinGecko"))

            // The same rates count for the line beside it that does show a result.
            status = try await type("(2 ETH to USD) + 5 kg\n3 ETH to USD")
            XCTAssertTrue(coinsMatchResult("12,000", on: surface, in: window))
            XCTAssertTrue(try stage.footerText(of: window, surface).contains("CoinGecko"), "\(surface)")
            status = try await type("(1 GBP to USD) + 5 kg\n100 JPY to USD")
            XCTAssertEqual(status.summary, "JPY to USD uses a bundled fallback rate", "\(surface)")
            XCTAssertEqual(status.rows[0].details.first, "Not in the downloaded table, so a bundled fallback rate is used: JPY to USD.")
            _ = try await type("2 ETH to USD\n1 $AAPL")
        }
    }

    // MARK: Pairs from the bundled table

    func testAPairMissingFromACurrentTableWarnsWhileItsResultIsOnScreen() async throws {
        let workspace = try await stage.open("1 GBP to USD")
        let window = stage.show(.quick)
        try await waitUntil("the bundled rate") { self.stage.shows("1.25", in: window) }
        XCTAssertEqual(workspace.rateSummary?.kind, .current)
        let status = workspace.marketStatus(on: .quick)
        XCTAssertEqual(status.symbol, MarketStatusSummary.attentionSymbol)
        XCTAssertEqual(status.summary, "GBP to USD uses a bundled fallback rate")

        try stage.type("1 EUR to USD", in: window)
        try await waitUntil("the downloaded rate") { self.stage.shows("2 USD", in: window) }
        XCTAssertEqual(workspace.marketStatus(on: .quick).symbol, MarketStatusSummary.calmSymbol)
        XCTAssertEqual(workspace.marketStatus(on: .quick).summary, "Currency rates are current")

        // The rate was looked up, but the line has no result to warn about.
        try stage.type("(1 GBP to USD) + 5 kg", in: window)
        try await waitUntil("no result") { !self.stage.shows("USD", in: window) && self.stage.hasPublished(in: window) }
        XCTAssertFalse(workspace.marketStatus(on: .quick).needsAttention)
    }

    // MARK: Growing old

    func testTheStatusesTurnStaleOnTimeWhileNobodyTouchesTheNote() async throws {
        let market = stage.market, start = market.now
        // The coin's price is two seconds older than the others, so it is the first to go.
        market.coinAge = 2
        let workspace = try await stage.open("2 ETH to USD\n1 $AAPL\n2 chỉ vàng")
        stage.show(.workspace)
        workspace.checkMarketPrices()
        func status() -> MarketStatusSummary { workspace.marketStatus(on: .workspace) }
        try await waitUntil("the prices") { status().rows.count == 4 && !status().needsAttention }
        XCTAssertEqual(status().summary, "Rates and prices are current")
        try await waitUntil("the alarm for the coin price") { market.nextAlarm == start.addingTimeInterval(3599) }

        // Nobody looks at the note any more. A second before the alarm, nothing has changed.
        market.isOnScreen = false
        let requests = market.allRequests
        market.advance(by: 3598)
        XCTAssertEqual(market.nextAlarm, start.addingTimeInterval(3599))
        XCTAssertEqual(status().summary, "Rates and prices are current")
        market.advance(by: 1)
        try await waitUntil("the coin price to grow old") { status().needsAttention }
        XCTAssertEqual(status().summary, "Coin prices are stale")
        try await waitUntil("the alarm for the others") { market.nextAlarm == start.addingTimeInterval(3601) }
        market.advance(by: 2)
        try await waitUntil("both of them") { status().summary == "3 price sources need attention" }
        XCTAssertEqual(market.allRequests, requests, "looking at the clock asks nobody for prices")
    }

    func testAPriceThatGrewOldUnusedIsCalledStaleTheMomentItsResultShows() async throws {
        for surface in TallyWorkspace.Surface.allCases {
            let stage = try MarketStage(), market = stage.market, start = market.now
            defer { stage.tearDown() }
            // The price arrives while no editor shows the note, so nothing watches its age.
            let workspace = try await stage.open("2 ETH to USD")
            workspace.checkMarketPrices()
            try await waitUntil("the price, which is kept for a day") { market.nextAlarm == start.addingTimeInterval(86_400) }
            market.isOnScreen = false
            market.advance(by: 2 * 3600)
            XCTAssertEqual(workspace.marketStatus(on: surface).summary, "Currency rates are current")
            let window = stage.show(surface)
            try await waitUntil("the result") { stage.shows("8,000", in: window) }
            XCTAssertEqual(workspace.marketStatus(on: surface).summary, "Coin prices are stale", "\(surface)")
            XCTAssertEqual(market.requests("coins"), 1)
        }
    }

    // MARK: Failed refreshes

    /// What the popover of the full window says about failed refreshes.
    private var failures: [String] {
        stage.workspace.marketStatus(on: .workspace).rows.flatMap(\.details).filter { $0.contains("refresh failed") }
    }

    /// Looks at the open note once, and returns when each kind of price has been asked for or passed over.
    private func check() async throws {
        let looks = stage.market.looks
        stage.workspace.checkMarketPrices()
        try await waitUntil("a look at the note") { self.stage.market.looks >= looks + 3 }
    }

    /// The same when no request is due. The pause is for a wrong change to show up in, so being too short
    /// can't fail the test.
    private func checkWithoutRequests() async throws {
        let requests = stage.market.allRequests
        try await check()
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertEqual(stage.market.allRequests, requests)
    }

    func testAFailureStaysUntilThatSourceAnswersAgain() async throws {
        let market = stage.market
        let workspace = try await stage.open("2 ETH to USD\n1 $AAPL\n1 $SHS\n2 chỉ vàng")
        let note = try XCTUnwrap(workspace.library.selectedID)
        stage.show(.workspace)
        try await check()
        try await waitUntil("the prices") {
            let status = workspace.marketStatus(on: .workspace)
            return status.rows.count == 4 && !status.needsAttention
        }
        XCTAssertEqual(failures, [])

        market.advance(by: 10 * 60)
        market.failing = ["coins", "Yahoo Finance", "VNDirect", "gold"]
        try await check()
        let failed = [
            "Coin refresh failed. No coins.", "Stock refresh failed. Yahoo Finance: No Yahoo Finance. VNDirect: No VNDirect.",
            "Gold refresh failed. No gold.",
        ]
        try await waitUntil("the failures") { self.failures == failed }
        XCTAssertEqual(workspace.marketStatus(on: .workspace).summary, "Rates and prices are current", "the prices are ten minutes old")

        // None of these sends a request: too soon after a failure, out of sight, or nothing to ask for.
        try await checkWithoutRequests()
        XCTAssertEqual(failures, failed)
        market.isOnScreen = false
        try await checkWithoutRequests()
        market.isOnScreen = true
        workspace.library.create(title: "Plain", text: "1 + 1")
        XCTAssertEqual(failures, [], "this note needs none of them")
        try await checkWithoutRequests()
        workspace.library.select(note)
        try await checkWithoutRequests()
        XCTAssertEqual(failures, failed)

        // One provider's answer doesn't speak for the other's. CoinGecko repeats the very same prices.
        market.advance(by: 2 * 3600)
        market.failing = ["VNDirect"]
        try await check()
        try await waitUntil("three answers") { self.failures == ["Stock refresh failed. VNDirect: No VNDirect."] }
        market.advance(by: 2 * 3600)
        market.failing = []
        try await check()
        try await waitUntil("the last answer") { self.failures == [] }
    }

    func testAnAnswerWithNothingNewEndsTheFailure() async throws {
        let market = stage.market
        market.coins = ["bitcoin": 100_000, "ethereum": 4_000]
        let workspace = try await stage.open("2 ETH to USD")
        let window = stage.show(.workspace)
        try await check()
        try await waitUntil("the prices") { self.stage.shows("8,000", in: window) }
        market.advance(by: 10 * 60)
        market.failing = ["coins"]
        try await check()
        try await waitUntil("the failure") { self.failures == ["Coin refresh failed. No coins."] }

        // The next answer lacks bitcoin and repeats the price of ether, so no price and no expiry changes.
        market.advance(by: 2 * 3600)
        market.failing = []
        market.coins = ["ethereum": 4_000]
        try await check()
        try await waitUntil("the answer") { self.failures == [] }
        XCTAssertEqual(market.requests("coins"), 3)
        XCTAssertNil(workspace.coinError)
    }

    func testAFailedRateRefreshStaysUntilOneSucceeds() async throws {
        let workspace = try await stage.open("20 USD to EUR")
        func refresh() async throws {
            workspace.refreshRates()
            try await waitUntil("the refresh") { !workspace.isRefreshing }
        }
        stage.market.failing = ["rates"]
        try await refresh()
        XCTAssertEqual(workspace.rateError, "No rates.")
        XCTAssertEqual(workspace.marketStatus(on: .workspace).summary, "Currency rates are current")
        let requests = stage.market.requests("rates")
        await workspace.checkRates()
        XCTAssertEqual(stage.market.requests("rates"), requests, "it waits after a failure")
        XCTAssertEqual(workspace.rateError, "No rates.")

        stage.market.failing = []
        workspace.refreshRates()
        XCTAssertEqual(workspace.rateError, "No rates.", "nothing has answered yet")
        try await waitUntil("the refresh") { !workspace.isRefreshing }
        XCTAssertNil(workspace.rateError)
    }
}

/// When the workspace looks at the clock again, against the engine that decides what is out of date.
@MainActor
final class MarketStatusAgingTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_797_897_600)  // midnight UTC on 2026-12-22

    func testTheHourMatchesTheEngines() async throws {
        let stage = try MarketStage()
        defer { stage.tearDown() }
        let symbols = TallyParser().marketSymbols(in: "2 ETH to USD\n1 $AAPL\n2 chỉ vàng")
        let next = try XCTUnwrap(MarketStatusAging.nextChange(after: now, rates: nil, fetched: [now.addingTimeInterval(60), now], listed: []))
        XCTAssertEqual(next, now.addingTimeInterval(3601), "the oldest goes first")
        let atLimit = next.addingTimeInterval(-1)

        let coins = await stage.rates().snapshot().with(coinPrices: ["ETH": CoinPrice(usd: 4_000, asOf: now)])
        XCTAssertFalse(coins.coinStatus(for: symbols.coins, now: atLimit).isStale)
        XCTAssertTrue(coins.coinStatus(for: symbols.coins, now: next).isStale)

        let time = now
        let stocks = StockPriceService(cacheURL: stage.root.appending(path: "a.json"), now: { time }, yahoo: stage.market.yahoo, vndirect: stage.market.vndirect)
        try await stocks.refresh(for: symbols.tickers, isActive: true)
        let stockSnapshot = await stocks.snapshot()
        XCTAssertFalse(stockSnapshot.status(for: symbols.tickers, now: atLimit).isStale)
        XCTAssertTrue(stockSnapshot.status(for: symbols.tickers, now: next).isStale)

        let gold = GoldPriceService(cacheURL: stage.root.appending(path: "b.json"), now: { time }, sources: [stage.market.gold])
        try await gold.refresh(for: symbols.gold, isActive: true)
        let goldSnapshot = await gold.snapshot()
        XCTAssertFalse(goldSnapshot.status(for: symbols.gold, now: atLimit).isStale)
        XCTAssertTrue(goldSnapshot.status(for: symbols.gold, now: next).isStale)

        // The board's age in days, which warns from the first day on and then keeps counting. A price from this
        // very moment, or from a moment ahead of this Mac's clock, has nothing to say before that day is over.
        for early in [0, 0.5, -30] {
            XCTAssertEqual(MarketStatusAging.nextChange(after: now.addingTimeInterval(early), rates: nil, fetched: [], listed: [now]), now.addingTimeInterval(86_401))
        }
        for days in 1...3 {
            let before = now.addingTimeInterval(Double(days) * 86_400 - 7200)
            let day = try XCTUnwrap(MarketStatusAging.nextChange(after: before, rates: nil, fetched: [], listed: [now]))
            XCTAssertEqual(goldSnapshot.status(for: symbols.gold, now: day.addingTimeInterval(-1.5)).oldListing?.days, days == 1 ? nil : days - 1)
            XCTAssertEqual(goldSnapshot.status(for: symbols.gold, now: day).oldListing?.days, days)
            // Waking a moment early, or right at the limit, doesn't skip the day.
            XCTAssertEqual(MarketStatusAging.nextChange(after: day.addingTimeInterval(-0.5), rates: nil, fetched: [], listed: [now]), day)
        }
    }

    func testRatesTurnStaleAtTheStartOfTheirThirdDay() async throws {
        let stage = try MarketStage()
        defer { stage.tearDown() }
        let service = stage.rates()
        try await service.refresh()
        let snapshot = await service.snapshot()
        let now = stage.market.now
        let fresh = RateSummary(snapshot: snapshot, now: now)
        let staleAt = try XCTUnwrap(fresh.staleAt)
        XCTAssertNotEqual(RateSummary(snapshot: snapshot, now: staleAt.addingTimeInterval(-1)).kind, .stale)
        let stale = RateSummary(snapshot: snapshot, now: staleAt)
        XCTAssertEqual(stale.kind, .stale)
        XCTAssertNil(stale.staleAt)
        XCTAssertEqual(MarketStatusAging.nextChange(after: now, rates: fresh, fetched: [], listed: []), staleAt.addingTimeInterval(1))
        XCTAssertNil(MarketStatusAging.nextChange(after: staleAt.addingTimeInterval(1), rates: stale, fetched: [], listed: []), "nothing left to wait for")
    }
}

// MARK: - Stage

@MainActor
func waitUntil(
    _ what: String, timeout: Duration = .seconds(8), file: StaticString = #filePath, line: UInt = #line, _ condition: @MainActor () -> Bool
) async throws {
    let deadline = ContinuousClock.now + timeout
    while !condition() {
        guard ContinuousClock.now < deadline else { return XCTFail("Timed out waiting for \(what)", file: file, line: line) }
        try await Task.sleep(for: .milliseconds(10))
    }
}

/// A workspace with invented prices, and its window and quick notepad off every screen.
@MainActor
final class MarketStage {
    let root: URL
    let market = FakeMarket()
    private(set) var workspace: TallyWorkspace!
    private let suite = "MarketStage-\(UUID().uuidString)"
    private var windows: [NSWindow] = []

    init() throws {
        root = FileManager.default.temporaryDirectory.appending(path: "MarketStage-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    func tearDown() {
        for window in windows { window.close() }
        windows = []
        workspace = nil
        market.stopClock()
        try? FileManager.default.removeItem(at: root)
        UserDefaults().removePersistentDomain(forName: suite)
    }

    /// A table of today without pounds or coins.
    func rates() -> CurrencyRateService {
        let market = market
        return CurrencyRateService(cacheURL: root.appending(path: "exchange-rates.json"), now: { market.now }, transport: { request in
            try market.ask("rates")
            let day = market.now.formatted(Date.ISO8601FormatStyle(timeZone: .gmt).year().month().day())
            return market.answer(to: request, #"{"date":"\#(day)","usd":{"usd":1,"vnd":25000,"eur":0.5}}"#)
        })
    }

    @discardableResult
    func open(_ text: String) async throws -> TallyWorkspace {
        let market = market
        var exportIO = NoteExportIO(
            pasteboard: { .withUniqueName() }, chooseDestination: { [root] title, _ in root.appending(path: "\(title).txt") },
            writeData: { _, _ in }, presentError: { XCTFail("\($0): \($1)") }, locale: { Locale(identifier: "en_US") }
        )
        // What was exported stays in the footer for as long as any test looks at it.
        exportIO.statusLifetime = .seconds(3600)
        let workspace = TallyWorkspace(
            root: root, defaults: UserDefaults(suiteName: suite)!, currencyRates: rates(),
            prices: .init(
                coins: { request in
                    try market.ask("coins")
                    let prices = market.coins.map { #""\#($0)":{"usd":\#($1),"last_updated_at":\#(market.coinTime)}"# }
                    return market.answer(to: request, "{\(prices.joined(separator: ","))}")
                },
                yahoo: market.yahoo, vndirect: market.vndirect, gold: [market.gold],
                now: { market.now }, sleep: { try await market.sleep(until: $0) }, isNoteOnScreen: { market.look() }
            ),
            showsMenuBarItem: false, exportIO: exportIO
        )
        self.workspace = workspace
        workspace.preferences.numberStyle = .english
        workspace.preferences.appearance = .light
        workspace.library.edit(try XCTUnwrap(workspace.library.selected), text: text)
        workspace.refreshRates()
        try await waitUntil("the rates") { workspace.services != nil && !workspace.isRefreshing }
        return workspace
    }

    /// The editor and footer of one surface, in a window that is ordered in where no screen shows it.
    @discardableResult
    func show(_ surface: TallyWorkspace.Surface, size: NSSize = NSSize(width: 552, height: 360), appearance: NSAppearance.Name = .aqua) -> NSWindow {
        let frame = NSRect(origin: NSPoint(x: -6000, y: -6000), size: size)
        let window: NSWindow
        switch surface {
        case .workspace:
            window = NSWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
            window.contentView = NSHostingView(rootView: WindowStandIn(workspace: workspace))
        case .quick:
            let panel = QuickPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            panel.workspace = workspace
            window = panel
            window.contentView = NSHostingView(rootView: QuickNotepadView(workspace: workspace))
        }
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: appearance)
        window.setFrame(frame, display: false)
        window.orderFrontRegardless()
        window.contentView?.layoutSubtreeIfNeeded()
        windows.append(window)
        return window
    }

    /// What `TallyWindow` puts below its toolbar.
    private struct WindowStandIn: View {
        let workspace: TallyWorkspace

        var body: some View {
            let theme = workspace.preferences.colorTheme
            VStack(spacing: 0) {
                if let selected = workspace.library.selectedID, let services = workspace.services {
                    ZStack {
                        ForEach(workspace.library.notes) { note in
                            NoteEditor(
                                host: workspace.editorHost(for: note, services: services, surface: .workspace),
                                content: workspace.makeEditor(for: note, services: services, surface: .workspace),
                                text: note.text, isSelected: note.id == selected
                            )
                            .opacity(note.id == selected ? 1 : 0)
                            .zIndex(note.id == selected ? 1 : 0)
                        }
                    }
                }
                TallyWindowFooter(workspace: workspace)
            }
            .themed(theme)
            .background(Color(nsColor: theme.palette.windowBackground))
        }
    }

    /// The open note's editor.
    private func editorView(in window: NSWindow) -> TallyEditorView? {
        func all(_ view: NSView) -> [TallyEditorView] { (view as? TallyEditorView).map { [$0] } ?? view.subviews.flatMap(all) }
        window.contentView?.layoutSubtreeIfNeeded()
        return window.contentView.map(all)?.first { $0.textView.string == workspace.library.selected?.text }
    }

    func editor(in window: NSWindow) -> NSTextView? { editorView(in: window)?.textView }

    func type(_ text: String, in window: NSWindow) throws {
        let editor = try XCTUnwrap(editor(in: window))
        editor.insertText(text, replacementRange: NSRange(location: 0, length: editor.string.utf16.count))
    }

    func hasPublished(in window: NSWindow) -> Bool {
        guard let editor = editor(in: window) else { return false }
        return (editor.delegate as? TallyEditor.Coordinator)?.hasPublished(editor.string) == true
    }

    /// Whether the results column of the editor in `window` has a result with `text`.
    func shows(_ text: String, in window: NSWindow) -> Bool {
        guard let editor = editorView(in: window) else { return false }
        func tips(_ view: NSView) -> [String] { ((view as? NSButton)?.toolTip.map { [$0] } ?? []) + view.subviews.flatMap(tips) }
        return tips(editor).contains { $0.contains(text) }
    }

    static func footerHeight(_ surface: TallyWorkspace.Surface) -> CGFloat { surface == .quick ? 34 : 26 }

    /// The footer as drawn, once SwiftUI has caught up with the workspace.
    func footer(of window: NSWindow, _ surface: TallyWorkspace.Surface) throws -> CGImage {
        let content = try XCTUnwrap(window.contentView)
        RunLoop.main.run(until: .now.addingTimeInterval(0.05))
        content.layoutSubtreeIfNeeded()
        let bitmap = try XCTUnwrap(content.bitmapImageRepForCachingDisplay(in: content.bounds))
        content.cacheDisplay(in: content.bounds, to: bitmap)
        let scale = CGFloat(bitmap.pixelsWide) / content.bounds.width
        let height = Self.footerHeight(surface) * scale
        return try XCTUnwrap(bitmap.cgImage?.cropping(to: CGRect(
            x: 0, y: CGFloat(bitmap.pixelsHigh) - height, width: CGFloat(bitmap.pixelsWide), height: height
        )))
    }

    func footerText(of window: NSWindow, _ surface: TallyWorkspace.Surface) throws -> String {
        try readText(in: footer(of: window, surface))
    }
}

func readText(in image: CGImage) throws -> String {
    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    request.usesLanguageCorrection = false
    try VNImageRequestHandler(cgImage: image).perform([request])
    return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: " | ")
}

/// Price sources that answer from memory, or fail, and the clock they and the workspace go by. It stands still
/// at noon UTC on 2026-12-22 until the test moves it, so how long a test takes never shows in a price's age.
final class FakeMarket: @unchecked Sendable {
    struct Failure: LocalizedError {
        let source: String
        var errorDescription: String? { "No \(source)." }
    }

    private let lock = NSLock()
    private var time = Date(timeIntervalSince1970: 1_797_940_800)
    private var alarms: [UUID: (date: Date, continuation: CheckedContinuation<Void, any Error>)] = [:]
    private var isStopped = false
    private var counts: [String: Int] = [:]
    private var failingSources: Set<String> = []
    private var onScreen = true
    private var looked = 0
    private var age: TimeInterval = 0
    private var coinPrices = ["ethereum": 4_000]
    /// CoinGecko's own time for its prices, the same at every request.
    private var priced: Int?

    // MARK: The clock

    var now: Date { lock.withLock { time } }

    /// Moves the time on and wakes whoever waited for it.
    func advance(by interval: TimeInterval) {
        ring { time, alarm in alarm <= time } after: { time += interval }
    }

    /// Returns when the test has moved the time to `date`, or throws when the waiting task is cancelled.
    func sleep(until date: Date) async throws {
        // No time passes after the test, so nobody may be told that it did.
        if lock.withLock({ isStopped }) { return try await Task.sleep(for: .seconds(3600)) }
        let id = UUID()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                let isDone = lock.withLock {
                    if Task.isCancelled || date <= time { return true }
                    alarms[id] = (date, continuation)
                    return false
                }
                if isDone { continuation.resume() }
            }
        } onCancel: {
            lock.withLock { alarms.removeValue(forKey: id) }?.continuation.resume(throwing: CancellationError())
        }
        try Task.checkCancellation()
    }

    /// The first time anyone is waiting for.
    var nextAlarm: Date? { lock.withLock { alarms.values.map(\.date).min() } }

    /// Lets everyone go who still waits when a test ends.
    func stopClock() {
        ring { _, _ in true } after: { isStopped = true }
    }

    private func ring(where isDue: (_ time: Date, _ alarm: Date) -> Bool, after change: () -> Void) {
        let due = lock.withLock {
            change()
            let due = alarms.filter { isDue(time, $0.value.date) }
            for id in due.keys { alarms[id] = nil }
            return due.values
        }
        for alarm in due { alarm.continuation.resume() }
    }

    // MARK: The prices

    var failing: Set<String> { get { lock.withLock { failingSources } } set { lock.withLock { failingSources = newValue } } }
    var isOnScreen: Bool { get { lock.withLock { onScreen } } set { lock.withLock { onScreen = newValue } } }
    var coinAge: TimeInterval { get { lock.withLock { age } } set { lock.withLock { age = newValue } } }
    /// CoinGecko's prices in dollars, by its own names.
    var coins: [String: Int] { get { lock.withLock { coinPrices } } set { lock.withLock { coinPrices = newValue } } }

    /// Whether the note is in sight. The workspace asks once for each kind of price whenever it looks at a note.
    func look() -> Bool {
        lock.withLock {
            looked += 1
            return onScreen
        }
    }
    var looks: Int { lock.withLock { looked } }

    var coinTime: Int {
        lock.withLock {
            if priced == nil { priced = Int(time.timeIntervalSince1970 - age) }
            return priced!
        }
    }

    func requests(_ source: String) -> Int { lock.withLock { counts[source, default: 0] } }
    var allRequests: [String: Int] { lock.withLock { counts } }

    func ask(_ source: String) throws {
        let fails = lock.withLock {
            counts[source, default: 0] += 1
            return failingSources.contains(source)
        }
        if fails { throw Failure(source: source) }
    }

    func answer(to request: URLRequest, _ body: String) -> (Data, URLResponse) {
        (Data(body.utf8), HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
    }

    var yahoo: any StockQuoteSource { Stocks(market: self, name: StockProvider.yahoo.name) }
    var vndirect: any StockQuoteSource { Stocks(market: self, name: StockProvider.vndirect.name) }
    var gold: any GoldPriceSource { Gold(market: self) }

    private struct Stocks: StockQuoteSource {
        let market: FakeMarket
        let name: String

        /// Every ticker is a company at 200 USD, except those that begin with `NONE`.
        func quote(for symbol: String, in stockMarket: StockMarket, now: Date) async throws -> StockQuote? {
            try market.ask(name)
            guard !symbol.hasPrefix("NONE") else { return nil }
            let date = now.timeIntervalSinceReferenceDate
            let fields: [String: Any] = [
                "price": 200, "currencyCode": "USD", "company": "Example", "exchange": "Example", "asOf": date, "fetched": date,
            ]
            return try JSONDecoder().decode(StockQuote.self, from: JSONSerialization.data(withJSONObject: fields))
        }
    }

    private struct Gold: GoldPriceSource {
        let market: FakeMarket
        let id = "fake"
        let types: Set<GoldType> = [.sjcBar, .ring]

        func quotes(now: Date) async throws -> [GoldQuote] {
            try market.ask("gold")
            return types.map {
                GoldQuote(type: $0, product: $0.name, buy: 131_000_000, sell: 135_000_000, source: "PNJ", asOf: now, timeKind: .board, fetched: now)
            }
        }
    }
}

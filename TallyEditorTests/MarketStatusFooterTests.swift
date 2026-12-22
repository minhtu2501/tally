import AppKit
import SwiftUI
import TallyEngine
import XCTest

/// Both footers as drawn, with one button where the status lines used to be, and the popovers a click on it
/// opens. The windows are real and the clicks go through them, but no screen shows them.
@MainActor
final class MarketStatusFooterTests: XCTestCase {
    private var root: URL!
    private var suite: String!
    private var defaults: UserDefaults!

    private var stage: MarketStage!

    override func setUpWithError() throws {
        stage = try MarketStage()
        root = FileManager.default.temporaryDirectory.appending(path: "MarketStatusFooterTests-\(UUID().uuidString)")
        suite = "MarketStatusFooterTests-\(UUID().uuidString)"
        defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    }

    override func tearDown() async throws {
        stage.tearDown()
        try? FileManager.default.removeItem(at: root)
        defaults.removePersistentDomain(forName: suite)
    }

    /// Offline, so the rates are the bundled fallback and the refresh fails: before, both footers spelled that out.
    private func makeWorkspace() async throws -> TallyWorkspace {
        let rates = CurrencyRateService(
            cacheURL: root.appending(path: "exchange-rates.json"), transport: { _ in throw URLError(.notConnectedToInternet) }
        )
        let workspace = TallyWorkspace(root: root, defaults: defaults, currencyRates: rates, showsMenuBarItem: false)
        workspace.preferences.appearance = .light
        // Not becameActive(), which would also run the automatic backup.
        workspace.refreshRates()
        for _ in 0..<100 where workspace.rateSummary == nil || workspace.isRefreshing {
            try await Task.sleep(for: .milliseconds(50))
        }
        XCTAssertEqual(workspace.rateSummary?.title, "Bundled fallback rates")
        return workspace
    }

    func testTheWindowFooterShowsTheButtonInsteadOfTheStatusLines() async throws {
        let workspace = try await makeWorkspace()
        // The window gives its footer the theme's colors and background.
        try assertFooter(TallyWindowFooter(workspace: workspace).themed(workspace.preferences.colorTheme)
            .background(Color(nsColor: workspace.preferences.colorTheme.palette.windowBackground)), size: NSSize(width: 640, height: 40), workspace: workspace, surface: .workspace)
    }

    func testTheQuickNotepadFooterShowsTheButtonInsteadOfTheStatusLines() async throws {
        let workspace = try await makeWorkspace()
        // The quick notepad's footer is its bottom 34 points.
        try assertFooter(QuickNotepadView(workspace: workspace), size: NSSize(width: 552, height: 360), workspace: workspace, surface: .quick, footerHeight: 34)
    }

    // MARK: The button

    /// SwiftUI draws the button itself and gives no accessibility elements to its own process, so the words
    /// are read from the view it builds, and the icon from what is drawn.
    func testTheButtonIsLabeledWithWhatTheModelSays() async throws {
        let workspace = try await stage.open("20 USD to EUR")
        for summary in ["Currency rates are current", "Currency rates are stale"] {
            for surface in TallyWorkspace.Surface.allCases {
                let expected = workspace.marketStatus(on: surface).button
                XCTAssertEqual(expected.summary, summary)
                let buttons = parts(of: MarketStatusControl(workspace: workspace, surface: surface).body, as: MarketStatusButton.self)
                XCTAssertEqual(buttons.map(\.content), [expected])
                let button = try XCTUnwrap(buttons.first).body
                // The tooltip, the accessibility label and the accessibility value; nothing else is said.
                XCTAssertEqual(parts(of: button, as: Text.self), [Text(verbatim: summary), Text(verbatim: "Rates and prices"), Text(verbatim: summary)])
                XCTAssertEqual(parts(of: button, as: Image.self), [Image(systemName: expected.symbol)])
            }
            stage.market.advance(by: 4 * 86_400)
            stage.market.failing = ["rates"]
            await workspace.checkRates()
        }
    }

    func testTheIconGetsItsBadgeOnlyWhileSomethingNeedsAttention() async throws {
        let workspace = try await stage.open("20 USD to EUR")
        for symbol in ["clock", "clock.badge.exclamationmark"] {
            for appearance in [NSAppearance.Name.aqua, .darkAqua] {
                for surface in TallyWorkspace.Surface.allCases {
                    XCTAssertEqual(workspace.marketStatus(on: surface).symbol, symbol)
                    let drawn = try icon(in: stage.footer(of: stage.show(surface, appearance: appearance), surface), surface)
                    for candidate in ["clock", "clock.badge.exclamationmark", "heart"] {
                        let reference = try icon(in: footer(with: candidate, surface, appearance), surface)
                        let difference = differingPixels(drawn, reference)
                        if candidate == symbol {
                            XCTAssertLessThan(difference, 5, "\(surface) \(appearance.rawValue): not \(symbol)")
                        } else {
                            XCTAssertGreaterThan(difference, 40, "\(surface) \(appearance.rawValue): can’t tell \(candidate) from \(symbol)")
                        }
                    }
                }
            }
            stage.market.advance(by: 4 * 86_400)
            stage.market.failing = ["rates"]
            await workspace.checkRates()
        }
    }

    // MARK: The popover

    func testAClickOpensThePopoverAboveItsOwnButton() async throws {
        let workspace = try await stage.open("20 USD to EUR")
        let window = stage.show(.workspace), panel = stage.show(.quick)
        try click(.quick, in: panel)
        try await waitUntil("the panel's popover") { self.popover(of: panel) != nil }
        XCTAssertNil(popover(of: window))
        XCTAssertTrue(TallyQuickPanelController.isPart(of: panel, popover(of: panel)))

        // The other button takes it over; there is never a second popover.
        try click(.workspace, in: window)
        try await waitUntil("the window's popover") { self.popover(of: window) != nil && self.popover(of: panel) == nil }
        XCTAssertEqual(workspace.marketStatusSurface, .workspace)
        try click(.workspace, in: window)
        try await waitUntil("the popover to close") { self.popover(of: window) == nil }
        XCTAssertNil(workspace.marketStatusSurface)
    }

    func testThePopoverGoesAwayWithItsWindow() async throws {
        let workspace = try await stage.open("20 USD to EUR")
        let panel = stage.show(.quick), quick = TallyQuickPanelController(workspace: workspace)
        /// Hides the full window with its popover open, and shows it again.
        func hides(_ what: String, by hide: (NSWindow) -> Void) async throws {
            let window = stage.show(.workspace)
            workspace.trackWindow(window)
            try click(.workspace, in: window)
            try await waitUntil("the window's popover") { self.popover(of: window) != nil }
            quick.dismiss()
            workspace.hidWindow(panel)
            workspace.closedWindow(panel)
            XCTAssertEqual(workspace.marketStatusSurface, .workspace, "\(what): that was another window")
            hide(window)
            XCTAssertNil(workspace.marketStatusSurface, what)
            try await waitUntil("the popover to close") { self.popover(of: window) == nil }
            let next = stage.show(.workspace)
            try await Task.sleep(for: .milliseconds(200))
            XCTAssertNil(popover(of: next), "\(what): the window came back with its popover")
        }
        try await hides("closed") {
            workspace.closedWindow($0)
            $0.orderOut(nil)
        }
        try await hides("hidden with the shortcut") { _ in workspace.toggleWindow() }
        try await hides("minimized") { workspace.hidWindow($0) }
        try await hides("app hidden") { _ in workspace.hidWindow() }

        try click(.quick, in: panel)
        try await waitUntil("the panel's popover") { self.popover(of: panel) != nil }
        workspace.hidWindow()
        XCTAssertEqual(workspace.marketStatusSurface, .quick, "the panel's popover isn't the window's to close")
        quick.dismiss()
        XCTAssertNil(workspace.marketStatusSurface)
    }

    func testALongPopoverScrollsAboveItsLinkAndButton() async throws {
        // Out of sight, nothing is looked up, so every ticker is missing.
        stage.market.isOnScreen = false
        let letters = "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
        let tickers = letters.prefix(24).flatMap { a in letters.map { b in "1 $Q\(a)\(b)Q" } }
        for (note, scrolls) in [("20 USD to EUR", false), (tickers.joined(separator: "\n"), true)] {
            let workspace = try await stage.open(note)
            let panel = stage.show(.quick)
            if scrolls { try await waitUntil("the tickers") { workspace.rateUsage(on: .quick).symbols.tickers.count == tickers.count } }
            try click(.quick, in: panel)
            try await waitUntil("the popover") { self.popover(of: panel) != nil }
            try await Task.sleep(for: .milliseconds(300))
            let popover = try XCTUnwrap(popover(of: panel)), content = try XCTUnwrap(popover.contentView)
            func scrollViews(_ view: NSView) -> [NSScrollView] { ((view as? NSScrollView).map { [$0] } ?? []) + view.subviews.flatMap(scrollViews) }
            let scroll = scrollViews(content).first
            XCTAssertEqual(scroll != nil, scrolls)
            XCTAssertLessThan(popover.frame.height, 530, "it fits on the smallest Mac screen")
            if let scroll {
                XCTAssertGreaterThan(try XCTUnwrap(scroll.documentView).frame.height, 2 * scroll.frame.height)
                XCTAssertEqual(scroll.frame.height, MarketStatusDetails.tallestRows, accuracy: 1)
            }
            let text = try readText(in: drawn(content))
            for words in ["Currency rates", "Data sources and privacy", "Refresh Rates"] { XCTAssertTrue(text.contains(words), "\(words): \(text)") }
            workspace.marketStatusSurface = nil
            try await waitUntil("the popover to close") { self.popover(of: panel) == nil }
        }
    }

    func testAClickInThePanelsPopoverStaysInsideTheQuickNotepad() {
        let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 200, height: 100), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        let popover = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 100, height: 50), styleMask: [.borderless], backing: .buffered, defer: true)
        let elsewhere = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 100, height: 50), styleMask: [.borderless], backing: .buffered, defer: true)
        for window in [panel, popover, elsewhere] { window.isReleasedWhenClosed = false }
        panel.addChildWindow(popover, ordered: .above)
        defer { panel.removeChildWindow(popover) }
        XCTAssertTrue(TallyQuickPanelController.isPart(of: panel, panel))
        XCTAssertTrue(TallyQuickPanelController.isPart(of: panel, popover))
        XCTAssertFalse(TallyQuickPanelController.isPart(of: panel, elsewhere))
        XCTAssertFalse(TallyQuickPanelController.isPart(of: panel, nil))
    }

    // MARK: Under pressure

    func testALongMessageGivesWayToTheSumTheCreditAndTheButton() async throws {
        let workspace = try await stage.open("2 ETH to USD\n1 + 2\n3 + 4")
        workspace.library.rename(workspace.library.selected!, to: "A very long name for a notepad about everything we spent on the trip in summer")
        workspace.exportCurrentNote(format: .plainText)
        XCTAssertTrue(try XCTUnwrap(workspace.exportStatus).message.count > 80)
        for surface in TallyWorkspace.Surface.allCases {
            // The narrowest the full window gets.
            let window = stage.show(surface, size: NSSize(width: surface == .quick ? 552 : 520, height: 360))
            workspace.checkMarketPrices()
            try await waitUntil("the CoinGecko price") { self.stage.shows("8,000", in: window) }
            let before = try stage.footerText(of: window, surface)
            XCTAssertTrue(before.contains("Exported A very long"), before)
            XCTAssertTrue(before.contains("CoinGecko"), before)

            let editor = try XCTUnwrap(stage.editor(in: window))
            editor.setSelectedRange((editor.string as NSString).range(of: "1 + 2\n3 + 4"))
            try await waitUntil("the sum") { workspace.selectionTotal(on: surface) != nil }
            let footer = try stage.footer(of: window, surface), text = try readText(in: footer)
            for words in ["Exported", "Sum 10", "CoinGecko"] { XCTAssertTrue(text.contains(words), "\(surface): \(text)") }
            XCTAssertFalse(text.contains("summer"), text)
            XCTAssertLessThan(differingPixels(try icon(in: footer, surface), try icon(in: self.footer(with: "clock", surface, .aqua), surface)), 5)

            // Even a sum too long for the whole footer pushes neither the credit nor the button away.
            let digits = String(repeating: "9", count: 36)
            try stage.type("2 ETH to USD\n\(digits)\n\(digits)", in: window)
            try await waitUntil("the long numbers") { self.stage.hasPublished(in: window) && self.stage.shows("8,000", in: window) }
            editor.setSelectedRange((editor.string as NSString).range(of: "\(digits)\n\(digits)"))
            try await waitUntil("the long sum") { workspace.selectionTotal(on: surface) != nil }
            let full = try stage.footer(of: window, surface), crowded = try readText(in: full)
            XCTAssertTrue(crowded.contains("CoinGecko"), crowded)
            XCTAssertTrue(crowded.contains("Sum"), crowded)
            XCTAssertLessThan(differingPixels(try icon(in: full, surface), try icon(in: self.footer(with: "clock", surface, .aqua), surface)), 5)
            try stage.type("2 ETH to USD\n1 + 2\n3 + 4", in: window)
        }
    }

    func testNothingMovesWhenTheReadoutComesAndGoes() async throws {
        let workspace = try await stage.open("1 + 2\n3 + 4")
        for surface in TallyWorkspace.Surface.allCases {
            let window = stage.show(surface)
            try await waitUntil("the results") { self.stage.shows("7", in: window) }
            let before = try stage.footer(of: window, surface)
            try XCTUnwrap(stage.editor(in: window)).selectAll(nil)
            try await waitUntil("the sum") { workspace.selectionTotal(on: surface) != nil }
            let after = try stage.footer(of: window, surface)
            let text = try readText(in: after)
            for words in ["2 lines", "Sum 10", "Avg 5"] { XCTAssertTrue(text.contains(words), text) }
            let scale = after.width / 552, side = CGRect(x: 0, y: 0, width: 150 * scale, height: after.height)
            for part in [side, side.offsetBy(dx: CGFloat(after.width) - side.width, dy: 0)] {
                XCTAssertEqual(differingPixels(try XCTUnwrap(before.cropping(to: part)), try XCTUnwrap(after.cropping(to: part))), 0)
            }
        }
    }

    // MARK: Helpers

    /// Clicks the footer's button in `window`, as the mouse would.
    private func click(_ surface: TallyWorkspace.Surface, in window: NSWindow) throws {
        window.contentView?.layoutSubtreeIfNeeded()
        let middle = Self.buttonMiddle(surface), point = NSPoint(x: window.frame.width - middle.x, y: middle.y)
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            window.sendEvent(try XCTUnwrap(NSEvent.mouseEvent(
                with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
            )))
        }
    }

    private func popover(of window: NSWindow) -> NSWindow? { window.childWindows?.first(where: \.isVisible) }

    /// The values of one type anywhere in a view, in the order SwiftUI keeps them.
    private func parts<Part>(of view: Any, as type: Part.Type) -> [Part] {
        if let part = view as? Part { return [part] }
        var mirror: Mirror? = Mirror(reflecting: view)
        var found: [Part] = []
        while let current = mirror {
            found += current.children.flatMap { parts(of: $0.value, as: type) }
            mirror = current.superclassMirror
        }
        return found
    }

    /// The footer drawn with nothing but a symbol, by this test's own view, to compare the real one with.
    private func footer(with symbol: String, _ surface: TallyWorkspace.Surface, _ appearance: NSAppearance.Name) throws -> CGImage {
        let theme = stage.workspace.preferences.colorTheme
        let isQuick = surface == .quick
        let view = VStack(spacing: 0) {
            Spacer()
            HStack {
                Label("Saved on this Mac", systemImage: "checkmark.circle")
                Spacer()
                Button {} label: { Image(systemName: symbol).imageScale(.medium) }.buttonStyle(.borderless)
            }
            .font(.caption)
            .foregroundStyle(.dimmed)
            .padding(.horizontal, isQuick ? 14 : 22)
            .padding(isQuick ? .vertical : .bottom, isQuick ? 6 : 10)
            .frame(minHeight: isQuick ? 34 : nil)
        }
        .themed(theme)
        .background(Color(nsColor: theme.palette.windowBackground))
        let window = NSWindow(contentRect: NSRect(x: -6000, y: -6000, width: 300, height: 100), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: appearance)
        window.contentView = NSHostingView(rootView: view)
        window.orderFrontRegardless()
        defer { window.close() }
        return try stage.footer(of: window, surface)
    }

    /// The 16 by 16 points around the middle of the button, clear of the quick notepad's border.
    private func icon(in footer: CGImage, _ surface: TallyWorkspace.Surface) throws -> CGImage {
        let scale = CGFloat(footer.height) / MarketStage.footerHeight(surface), middle = Self.buttonMiddle(surface)
        return try XCTUnwrap(footer.cropping(to: CGRect(
            x: CGFloat(footer.width) - (middle.x + 8) * scale, y: CGFloat(footer.height) - (middle.y + 8) * scale,
            width: 16 * scale, height: 16 * scale
        )))
    }

    /// Where the button is, from the bottom trailing corner.
    private static func buttonMiddle(_ surface: TallyWorkspace.Surface) -> CGPoint {
        surface == .quick ? CGPoint(x: 21, y: 17) : CGPoint(x: 29, y: 18)
    }

    /// A view on white, since the popover's own background isn't part of it.
    private func drawn(_ view: NSView) throws -> CGImage {
        let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: bitmap)
        let image = try XCTUnwrap(bitmap.cgImage), bounds = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        let context = try XCTUnwrap(CGContext(
            data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(bounds)
        context.draw(image, in: bounds)
        return try XCTUnwrap(context.makeImage())
    }

    /// How many pixels differ clearly.
    private func differingPixels(_ one: CGImage, _ other: CGImage) -> Int {
        guard one.width == other.width, one.height == other.height else { return .max }
        func pixels(_ image: CGImage) -> [UInt8] {
            var bytes = [UInt8](repeating: 0, count: image.width * image.height * 4)
            bytes.withUnsafeMutableBytes { buffer in
                let context = CGContext(
                    data: buffer.baseAddress, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4,
                    space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                )
                context?.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            }
            return bytes
        }
        let first = pixels(one), second = pixels(other)
        return stride(from: 0, to: first.count, by: 4).count { start in
            (start..<start + 3).contains { abs(Int(first[$0]) - Int(second[$0])) > 32 }
        }
    }

    /// Reads the drawn footer: the save status is there, and no status line is.
    private func assertFooter(
        _ view: some View, size: NSSize, workspace: TallyWorkspace, surface: TallyWorkspace.Surface, footerHeight: CGFloat? = nil,
        file: StaticString = #filePath, line: UInt = #line
    ) throws {
        XCTAssertEqual(workspace.marketStatus(on: surface).symbol, MarketStatusSummary.attentionSymbol, file: file, line: line)
        for appearance: NSAppearance.Name in [.aqua, .darkAqua] {
            let host = NSHostingView(rootView: view)
            let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.appearance = NSAppearance(named: appearance)
            window.contentView = host
            defer { window.close() }
            RunLoop.main.run(until: .now.addingTimeInterval(0.3))
            host.layoutSubtreeIfNeeded()
            let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: bitmap)
            let scale = CGFloat(bitmap.pixelsWide) / host.bounds.width
            let footer = footerHeight ?? size.height
            let image = try XCTUnwrap(bitmap.cgImage?.cropping(to: CGRect(
                x: 0, y: (size.height - footer) * scale, width: size.width * scale, height: footer * scale
            )))

            let text = try readText(in: image)
            XCTAssertTrue(text.contains("Saved on this Mac"), "\(appearance.rawValue): \(text)", file: file, line: line)
            for words in ["rates", "Rates", "fallback", "2025"] {
                XCTAssertFalse(text.contains(words), "\(appearance.rawValue): the footer still says \(text)", file: file, line: line)
            }
        }
    }
}

import AppKit
import SwiftUI
import TallyEngine
import XCTest

/// Selecting lines shows their count, sum and average below the editor.
@MainActor
final class SelectionTotalTests: XCTestCase {
    private let english = Locale(identifier: "en_US")
    private let vietnamese = Locale(identifier: "vi_VN")

    // MARK: Which lines count, and how they add up

    func testThreeMoneyLinesAddUpAsTheirTotalWould() throws {
        let note = "Ăn tối: 300K VND\nTaxi: 120K VND\nCafe: 80K VND\ntotal\navg"
        let shown = try results(note, vietnamese)
        let total = try XCTUnwrap(try selectionTotal(note, vietnamese, selecting: lines(0...2, of: note)))
        XCTAssertEqual(total.count, 3)
        XCTAssertEqual(total.leftOut, 0)
        XCTAssertEqual(total.outcome, .totals(sum: shown[3], average: shown[4]))
        XCTAssertEqual(total.text, "3 lines · Sum \(shown[3]) · Avg \(shown[4])")
    }

    func testAggregatesAreLeftOutAndSaidSo() throws {
        let note = "100\n200\ntotal\n50 #an\n70 #an\n#an total\nchia đều #an #minh\n30 #minh"
        let total = try XCTUnwrap(try selectionTotal(note, english, selecting: all(note)))
        XCTAssertEqual(total.count, 5)
        XCTAssertEqual(total.leftOut, 3)
        XCTAssertEqual(total.outcome, .totals(sum: "450", average: "90"))
        XCTAssertTrue(total.help().contains("3 total lines are left out"), total.help())
        XCTAssertTrue(total.accessibilityText.contains("3 total lines are left out"))
        // Nothing left out, nothing said.
        let plain = try XCTUnwrap(try selectionTotal("1\n2", english, selecting: all("1\n2")))
        XCTAssertNil(plain.leftOutNote)
        XCTAssertFalse(plain.help().contains("left out"))
    }

    func testABlockWithItsOwnTotalIsNotCountedTwice() throws {
        let note = "100\n200\ntotal"
        let total = try XCTUnwrap(try selectionTotal(note, english, selecting: all(note)))
        XCTAssertEqual(total.outcome, .totals(sum: "300", average: "150"))
        XCTAssertEqual(total.text, "2 lines · Sum 300 · Avg 150")
        XCTAssertEqual(total.help(), """
            2 lines
            Sum 300
            Average 150
            1 total line is left out, so nothing is counted twice.
            Click a value to copy it, or Control-click for Copy Sum and Copy Average.
            """)
    }

    func testOnlyTotalsSelected() throws {
        let note = "10\n20\ntotal\navg"
        let total = try XCTUnwrap(try selectionTotal(note, english, selecting: lines(2...3, of: note)))
        XCTAssertEqual(total.count, 0)
        XCTAssertEqual(total.leftOut, 2)
        XCTAssertEqual(total.outcome, .onlyTotals)
        XCTAssertEqual(total.text, "0 lines · Only totals selected")
    }

    func testLinesWithoutANumericResultAreSkipped() throws {
        let note = "# Groceries\n100\nghi chú thôi\n1 / 0\ntoday\n\n200\n5 kg + 1 m"
        let total = try XCTUnwrap(try selectionTotal(note, english, selecting: all(note)))
        XCTAssertEqual(total.count, 2)
        XCTAssertEqual(total.leftOut, 0)
        XCTAssertEqual(total.outcome, .totals(sum: "300", average: "150"))
    }

    func testMixedCurrenciesAndUnitsShowAReasonInsteadOfASum() throws {
        for (note, reason) in [
            ("5 USD\n7 EUR", "Can’t add different currencies"),
            ("1 kg\n1 m", "Can’t add these units"),
            ("5\n7 USD", "Can’t add different kinds"),
            ("10%\n7 USD", "Can’t add different kinds"),
        ] {
            let total = try XCTUnwrap(try selectionTotal(note, english, selecting: all(note)), note)
            guard case .failure(let shown, let detail) = total.outcome else { return XCTFail("\(note): \(total)") }
            XCTAssertEqual(shown, reason, note)
            XCTAssertEqual(total.count, 2)
            XCTAssertEqual(total.text, "2 lines · \(reason)")
            XCTAssertEqual(total.help(), "2 lines\n\(reason). A total of these lines would be an error: \(detail)")
            // A total line agrees that these don't add up.
            guard case .error = try evaluate(note + "\ntotal", english).last?.kind else { return XCTFail(note) }
        }
    }

    func testUnitsAndPercentagesAddUpAsTotalDoes() throws {
        for note in ["1 km\n500 m\n20 cm", "10%\n5%\n2.5%", "2 h\n30 min", "1/3\n1/3\n1/3"] {
            let shown = try results(note + "\ntotal\navg", english)
            let count = note.split(separator: "\n").count
            let total = try XCTUnwrap(try selectionTotal(note, english, selecting: all(note)))
            XCTAssertEqual(total.outcome, .totals(sum: shown[count], average: shown[count + 1]), note)
        }
    }

    func testOneLineOrNoLinesShowNothing() throws {
        let note = "100\nghi chú\n200"
        // Inside one line.
        XCTAssertNil(try selectionTotal(note, english, selecting: [NSRange(location: 0, length: 3)]))
        // One line with a result, and one without.
        XCTAssertNil(try selectionTotal(note, english, selecting: lines(0...1, of: note)))
        // No lines with a result.
        XCTAssertNil(try selectionTotal("chỉ là\nghi chú", english, selecting: all("chỉ là\nghi chú")))
        // A caret.
        XCTAssertNil(try selectionTotal(note, english, selecting: [NSRange(location: 5, length: 0)]))
        XCTAssertNil(try selectionTotal(note, english, selecting: []))
        // A selection that only reaches into a line counts it.
        let touching = try XCTUnwrap(try selectionTotal(note, english, selecting: [NSRange(location: 2, length: 13)]))
        XCTAssertEqual(touching.count, 2)
        XCTAssertEqual(touching.text, "2 lines · Sum 300 · Avg 150")
    }

    func testASelectionEndingAtALineStartLeavesThatLineOut() throws {
        let note = "100\n200\n300"
        // Triple-clicking the first two lines selects through the second line break.
        let total = try XCTUnwrap(try selectionTotal(note, english, selecting: [NSRange(location: 0, length: 8)]))
        XCTAssertEqual(total.count, 2)
        XCTAssertEqual(total.outcome, .totals(sum: "300", average: "150"))
        // Only the line break at the end of a line still touches that line.
        XCTAssertNil(try selectionTotal(note, english, selecting: [NSRange(location: 3, length: 1)]))
        XCTAssertEqual(try selectionTotal(note, english, selecting: [NSRange(location: 3, length: 2)])?.count, 2)
    }

    func testTheLastLineWithoutALineBreak() throws {
        let note = "100\n200\n300"
        let total = try XCTUnwrap(try selectionTotal(note, english, selecting: [NSRange(location: 5, length: 6)]))
        XCTAssertEqual(total.count, 2)
        XCTAssertEqual(total.outcome, .totals(sum: "500", average: "250"))
        let withBreak = note + "\n"
        XCTAssertEqual(try selectionTotal(withBreak, english, selecting: all(withBreak))?.count, 3)
    }

    func testSeveralSelectionsCountEachLineOnce() throws {
        let note = "1\n2\n3\n4\n5"
        let total = try XCTUnwrap(try selectionTotal(note, english, selecting: [
            NSRange(location: 0, length: 3), NSRange(location: 2, length: 1), NSRange(location: 8, length: 1),
        ]))
        XCTAssertEqual(total.count, 3)
        XCTAssertEqual(total.outcome, .totals(sum: "8", average: "2.67"))
    }

    func testOneLineCountedBesideATotal() throws {
        // Two lines with results are selected, but one is a total: count the other.
        let total = try XCTUnwrap(try selectionTotal("7\ntotal", english, selecting: all("7\ntotal")))
        XCTAssertEqual(total.count, 1)
        XCTAssertEqual(total.countText, "1 line")
        XCTAssertEqual(total.outcome, .totals(sum: "7", average: "7"))
    }

    // MARK: In a real editor

    func testReadoutAppearsAndGoesAwayWithTheSelection() throws {
        let note = "Coffee: 45000 VND\nLunch: 120000 VND\nTaxi: 85000 VND\nNote to self\ntotal"
        let (view, reported, _) = try mountedEditor(note)
        XCTAssertNil(view.selectionTotal)
        view.textView.setSelectedRange(lines(0...0, of: note)[0])
        XCTAssertNil(view.selectionTotal, "One line shows nothing")
        view.textView.setSelectedRange(NSRange(location: 3, length: 20))
        let shown = try results(note, english)
        XCTAssertEqual(view.selectionTotal?.count, 2)
        view.textView.selectAll(nil)
        XCTAssertEqual(view.selectionTotal?.text, "3 lines · Sum \(shown[4]) · Avg 83,333.33 ₫")
        XCTAssertEqual(view.selectionTotal?.leftOut, 1)
        view.textView.setSelectedRange(NSRange(location: 4, length: 0))
        XCTAssertNil(view.selectionTotal)
        // The first report is the new editor saying it has no readout yet.
        XCTAssertEqual(reported.values.map { $0?.count }, [nil, 2, 3, nil])
    }

    func testDraggingWithinTheSameLinesReportsOnce() throws {
        let note = (1...40).map { "\($0)" }.joined(separator: "\n")
        let (view, reported, _) = try mountedEditor(note)
        for length in 3...8 { view.textView.setSelectedRange(NSRange(location: 0, length: length)) }
        // `1\n2\n3\n4\n` : lengths 3 and 4 touch lines 1–2, 5 and 6 lines 1–3, 7 and 8 lines 1–4.
        XCTAssertEqual(reported.values.map { $0?.count }, [nil, 2, 3, 4])
    }

    func testWrappedLinesCountOnceFromAnyRow() throws {
        let long = String(repeating: "chi phí đi lại ", count: 12) + ": 300"
        let note = "100\n\(long)\n200"
        let (view, _, _) = try mountedEditor(note, width: 360)
        let layout = try XCTUnwrap(view.textView.layoutManager)
        let longRange = NSRange(location: 4, length: (long as NSString).length)
        var rows = 0
        layout.enumerateLineFragments(forGlyphRange: layout.glyphRange(forCharacterRange: longRange, actualCharacterRange: nil)) { _, _, _, _, _ in rows += 1 }
        XCTAssertGreaterThan(rows, 2, "The long line wraps")
        // From the last visual row of the long line into the next line.
        view.textView.setSelectedRange(NSRange(location: NSMaxRange(longRange) - 3, length: 6))
        XCTAssertEqual(view.selectionTotal?.count, 2)
        XCTAssertEqual(view.selectionTotal?.outcome, .totals(sum: "500", average: "250"))
        // From the first line into the first visual row of the long line.
        view.textView.setSelectedRange(NSRange(location: 1, length: 5))
        XCTAssertEqual(view.selectionTotal?.outcome, .totals(sum: "400", average: "200"))
    }

    func testTheReadoutFollowsNewResultsAndFormatting() throws {
        let note = "1\n2"
        let (view, reported, coordinator) = try mountedEditor(note)
        view.textView.selectAll(nil)
        XCTAssertEqual(view.selectionTotal?.outcome, .totals(sum: "3", average: "1.5"))
        // Typing replaces the selection; a new selection over new results adds up the new values.
        view.textView.insertText("10\n20", replacementRange: view.textView.selectedRange())
        view.show(try presentation(of: view.textView.string, english))
        view.textView.selectAll(nil)
        XCTAssertEqual(view.selectionTotal?.outcome, .totals(sum: "30", average: "15"))
        // The other number style, from Settings.
        coordinator.update(using: services(), locale: vietnamese)
        view.show(try presentation(of: view.textView.string, vietnamese))
        XCTAssertEqual(view.selectionTotal?.outcome, .totals(sum: "30", average: "15"))
        view.textView.insertText("1,5\n2,25", replacementRange: NSRange(location: 0, length: (view.textView.string as NSString).length))
        view.show(try presentation(of: view.textView.string, vietnamese))
        view.textView.selectAll(nil)
        XCTAssertEqual(view.selectionTotal?.outcome, .totals(sum: "3,75", average: "1,88"))
        XCTAssertEqual(reported.values.last??.outcome, .totals(sum: "3,75", average: "1,88"))
    }

    func testTheEditorLayoutDoesNotMove() throws {
        let note = "100\n200\n300"
        let (view, _, _) = try mountedEditor(note)
        let frames = { view.subviews.map(\.frame) + [view.textView.frame, view.textView.visibleRect] }
        let before = frames()
        view.textView.selectAll(nil)
        view.layoutSubtreeIfNeeded()
        XCTAssertNotNil(view.selectionTotal)
        XCTAssertEqual(frames(), before)
        view.textView.setSelectedRange(NSRange(location: 0, length: 0))
        view.layoutSubtreeIfNeeded()
        XCTAssertEqual(frames(), before)
    }

    // MARK: In the app, with copying

    func testQuickPanelShowsAndCopiesTheSelectionTotal() async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "SelectionTotal-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let suite = "SelectionTotalTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let pasteboard = NSPasteboard.withUniqueName()
        defer {
            pasteboard.releaseGlobally()
            try? FileManager.default.removeItem(at: root)
            defaults.removePersistentDomain(forName: suite)
        }
        let cache = root.appending(path: "exchange-rates.json")
        try JSONSerialization.data(withJSONObject: ["date": "2026-12-19", "usd": ["usd": 1, "vnd": 25_000]]).write(to: cache)
        let io = NoteExportIO(
            pasteboard: { pasteboard }, chooseDestination: { _, _ in nil },
            writeData: { _, _ in }, presentError: { _, _ in XCTFail("Unexpected error") }, locale: { Locale(identifier: "en_US") }
        )
        let workspace = TallyWorkspace(
            root: root, defaults: defaults,
            currencyRates: CurrencyRateService(cacheURL: cache, transport: { _ in throw URLError(.notConnectedToInternet) }),
            showsMenuBarItem: false, exportIO: io
        )
        workspace.preferences.numberStyle = .english
        workspace.refreshRates()
        try await waitUntil { workspace.services != nil }
        let note = try XCTUnwrap(workspace.library.selected)
        workspace.library.edit(note, text: "Coffee: 45 USD\nLunch: 120 USD\nTaxi: 85 USD\ntotal")

        let panel = QuickPanel(contentRect: NSRect(x: 0, y: 0, width: 552, height: 360),
                               styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.workspace = workspace
        let host = NSHostingView(rootView: QuickNotepadView(workspace: workspace))
        panel.contentView = host
        host.layoutSubtreeIfNeeded()
        let editor = try XCTUnwrap(workspace.editorHost(for: note, services: XCTUnwrap(workspace.services), surface: .quick).editor)
        try await waitUntil { (editor.enclosingScrollView?.superview as? TallyEditorView)?.selectionTotaling != nil }
        // Results arrive after a short pause.
        try await Task.sleep(for: .milliseconds(200))
        let editorFrame = editor.convert(editor.bounds, to: nil)
        let size = host.fittingSize

        editor.selectAll(nil)
        try await waitUntil { workspace.selectionTotal(on: .quick) != nil }
        let total = try XCTUnwrap(workspace.selectionTotal(on: .quick))
        XCTAssertEqual(total.text, "3 lines · Sum 250 USD · Avg 83.33 USD")
        XCTAssertNil(workspace.selectionTotal(on: .workspace), "Each surface has its own selection")
        host.layoutSubtreeIfNeeded()
        XCTAssertEqual(editor.convert(editor.bounds, to: nil), editorFrame)
        XCTAssertEqual(host.fittingSize, size)
        XCTAssertTrue(panel.firstResponder === editor || panel.firstResponder == nil)

        workspace.copySelectionTotal(named: "sum", on: .quick, of: note.id)
        XCTAssertEqual(pasteboard.string(forType: .string), "250 USD")
        XCTAssertEqual(workspace.exportStatus?.message, "Copied sum 250 USD")
        XCTAssertEqual(editor.selectedRange(), NSRange(location: 0, length: (editor.string as NSString).length))

        editor.setSelectedRange(NSRange(location: 2, length: 0))
        try await waitUntil { workspace.selectionTotal(on: .quick) == nil }
        host.layoutSubtreeIfNeeded()
        XCTAssertEqual(editor.convert(editor.bounds, to: nil), editorFrame)
        // The copy message on the left is wider than `Saved on this Mac`; the height stays.
        XCTAssertEqual(host.fittingSize.height, size.height)
    }

    func testTheLabelCopiesWhatItShows() throws {
        var copied: [String] = []
        let total = SelectionTotal(count: 3, leftOut: 1, outcome: .totals(sum: "500.000 ₫", average: "166.666,67 ₫"))
        let label = SelectionTotalLabel(total: total) { copied.append($0) }
        let host = NSHostingView(rootView: label)
        host.layoutSubtreeIfNeeded()
        XCTAssertGreaterThan(host.fittingSize.width, 0)
        label.copy("sum")
        XCTAssertEqual(copied, ["sum"])
        XCTAssertEqual(total.copies, [.init(name: "sum", value: "500.000 ₫"), .init(name: "average", value: "166.666,67 ₫")])
        XCTAssertEqual(total.accessibilityText,
                       "Selection, 3 lines, sum 500.000 ₫, average 166.666,67 ₫. 1 total line is left out, so nothing is counted twice.")
    }

    // MARK: Helpers

    private final class Reports {
        var values: [SelectionTotal?] = []
    }

    private func mountedEditor(
        _ note: String, width: CGFloat = 720
    ) throws -> (TallyEditorView, Reports, TallyEditor.Coordinator) {
        let view = TallyEditorView()
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: width, height: 600), styleMask: [.titled],
                              backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.contentView = view
        view.setFont(.monospacedSystemFont(ofSize: 15, weight: .regular))
        let coordinator = TallyEditor.Coordinator()
        coordinator.view = view
        view.textView.delegate = coordinator
        let reports = Reports()
        view.onSelectionTotalChange = { reports.values.append($0) }
        view.replaceDocument(with: note)
        coordinator.update(using: services(), locale: english)
        view.show(try presentation(of: note, english))
        view.layoutSubtreeIfNeeded()
        addTeardownBlock { coordinator.stop() }
        return (view, reports, coordinator)
    }

    private func services() -> TallyEditor.Services {
        TallyEditor.Services(evaluator: TallyEvaluator(parser: TallyParser(locale: english)), context: context, formatter: formatter)
    }

    private var formatter: TallyFormatter { TallyFormatter(precision: 6) }

    private var context: EvaluationContext {
        EvaluationContext(units: TallyUnits(), exchangeRates: NoRates(), dates: CalendarDateEvaluator(),
                          clock: SystemEvaluationClock(), timeZones: SystemTimeZoneProvider())
    }

    private func evaluate(_ note: String, _ locale: Locale) throws -> [LineResult] {
        try TallyEvaluator(parser: TallyParser(locale: locale)).evaluate(note, context: context)
    }

    private func presentation(of note: String, _ locale: Locale) throws -> EditorPresentation {
        try EditorPresentation(results: evaluate(note, locale), formatter: formatter, locale: locale)
    }

    /// What the results column shows on each line.
    private func results(_ note: String, _ locale: Locale) throws -> [String] {
        try evaluate(note, locale).map { $0.formatted(with: formatter, locale: locale) }
    }

    private func selectionTotal(_ note: String, _ locale: Locale, selecting selections: [NSRange]) throws -> SelectionTotal? {
        let presentation = try presentation(of: note, locale)
        let totaling = SelectionTotaling(context: context, formatter: formatter, locale: locale)
        let spans = SelectionTotaling.touched(
            presentation.results, lineStarts: LineReference.lineStarts(in: note as NSString),
            selections: selections.filter { $0.length > 0 }
        )
        return totaling.total(of: presentation.results, in: spans)
    }

    private func all(_ note: String) -> [NSRange] { [NSRange(location: 0, length: (note as NSString).length)] }

    /// From the start of the first line to the end of the last, without its line break.
    private func lines(_ range: ClosedRange<Int>, of note: String) -> [NSRange] {
        let starts = LineReference.lineStarts(in: note as NSString)
        let text = note as NSString
        let end = range.upperBound + 1 < starts.count ? starts[range.upperBound + 1] - 1 : text.length
        return [NSRange(location: starts[range.lowerBound], length: end - starts[range.lowerBound])]
    }

    private func waitUntil(timeout: Duration = .seconds(3), _ condition: @MainActor () -> Bool) async throws {
        let deadline = ContinuousClock.now + timeout
        while !condition() {
            if ContinuousClock.now >= deadline { return XCTFail("Timed out") }
            try await Task.sleep(for: .milliseconds(10))
        }
    }

    private struct NoRates: ExchangeRateProviding {
        func rate(from: String, to: String) -> ExchangeRate? { nil }
    }
}

// MARK: Review round 1

extension SelectionTotalTests {
    /// From an edit until its results are published, the readout has no amounts to show or copy.
    func testNoAmountsFromTheOldTextAfterAReplacement() async throws {
        let note = "x = 10\nx\nline2\n# end"
        let (view, reports, coordinator) = try mountedEditor(note)
        try await waitUntil { coordinator.hasPublished(note) }
        view.textView.setSelectedRange(lines(1...2, of: note)[0])
        XCTAssertEqual(view.selectionTotal?.text, "2 lines · Sum 20 · Avg 10")

        let changed = "x = 80\nx\nline2\n# end"
        view.replaceDocument(with: changed)
        coordinator.update(using: services(), locale: english)
        XCTAssertEqual(view.textView.selectedRange(), lines(1...2, of: changed)[0])
        XCTAssertNil(view.selectionTotal, "The old amounts are gone as soon as the text changes")
        XCTAssertNil(reports.values.last ?? nil)
        try await waitUntil { coordinator.hasPublished(changed) }
        XCTAssertEqual(view.selectionTotal?.text, "2 lines · Sum 160 · Avg 80")
        XCTAssertEqual(reports.values.last??.text, "2 lines · Sum 160 · Avg 80")
    }

    /// The same note in the window and the quick notepad: an edit in one, undo, redo, and deleting a selected line.
    func testNoAmountsFromTheOldTextAcrossSurfacesUndoAndRedo() throws {
        let note = "x = 10\nx\nline2"
        let app = try SharedNote(note)
        for (edited, other) in [(app.main, app.quick), (app.quick, app.main)] {
            other.textView.setSelectedRange(lines(1...2, of: note)[0])
            XCTAssertEqual(other.view.selectionTotal?.text, "2 lines · Sum 20 · Avg 10")
            edited.replace("10", with: "80")
            XCTAssertEqual(other.textView.string, "x = 80\nx\nline2")
            XCTAssertNil(other.view.selectionTotal, "An edit in the other surface")
            other.settled()
            XCTAssertEqual(other.view.selectionTotal?.text, "2 lines · Sum 160 · Avg 80")
            app.undo()
            XCTAssertEqual(other.textView.string, note)
            XCTAssertNil(other.view.selectionTotal, "Undo")
            other.settled()
            XCTAssertEqual(other.view.selectionTotal?.text, "2 lines · Sum 20 · Avg 10")
            app.redo()
            XCTAssertNil(other.view.selectionTotal, "Redo")
            other.settled()
            XCTAssertEqual(other.view.selectionTotal?.text, "2 lines · Sum 160 · Avg 80")
            app.undo()
            other.settled()
            edited.settled()
        }
        // Deleting a selected line, in the surface that holds the selection.
        app.quick.textView.setSelectedRange(lines(1...2, of: note)[0])
        app.quick.textView.setSelectedRange(NSRange(location: 7, length: 8))
        XCTAssertEqual(app.quick.view.selectionTotal?.text, "2 lines · Sum 20 · Avg 10")
        app.main.replace("\nline2", with: "")
        XCTAssertEqual(app.quick.textView.string, "x = 10\nx")
        XCTAssertNil(app.quick.view.selectionTotal)
        app.quick.settled()
        XCTAssertNil(app.quick.view.selectionTotal, "One line with a result is left")
    }

    /// A valid sum stays when only the average is out of range.
    func testASumIsShownWhenOnlyTheAverageFails() throws {
        let tiny = "0." + String(repeating: "0", count: 127) + "1"
        let note = "\(tiny)\n0"
        let lines = Array(try evaluate(note + "\ntotal\navg", english).suffix(2))
        guard case .value = lines[0].kind, case .error(let average) = lines[1].kind else { return XCTFail("\(lines.map(\.kind))") }
        let total = try XCTUnwrap(try selectionTotal(note, english, selecting: all(note)))
        let sum = lines[0].formatted(with: formatter, locale: english)
        XCTAssertEqual(total.outcome, .sumOnly(sum: sum, averageReason: "Out of range", detail: average.message))
        XCTAssertEqual(total.text, "2 lines · Sum \(sum) · Avg out of range")
        XCTAssertTrue(total.help().contains("The average would be an error: \(average.message)"), total.help())
        XCTAssertEqual(total.copies.map(\.name), ["sum"])
    }

    /// The short reason is what the engine reported where it stopped, not a guess from every selected value.
    func testTheShortReasonIsTheEngines() throws {
        let huge = "3" + String(repeating: "0", count: 165)
        let note = "\(huge)\n\(huge)\n1 m"
        guard case .error(let engine) = try evaluate(note + "\ntotal", english).last?.kind else { return XCTFail() }
        let total = try XCTUnwrap(try selectionTotal(note, english, selecting: all(note)))
        XCTAssertEqual(total.text, "3 lines · Out of range")
        XCTAssertEqual(total.outcome, .failure(reason: "Out of range", detail: engine.message))
        // Units stop the total before the range does.
        let units = "1 m\n1 kg\n\(huge)\n\(huge)"
        XCTAssertEqual(try selectionTotal(units, english, selecting: all(units))?.text, "4 lines · Can’t add these units")
    }

    /// When the readout is cut short, both values are still in its tooltip and its context menu.
    func testBothValuesStayReachableWhenNarrow() throws {
        let total = SelectionTotal(count: 3, leftOut: 1, outcome: .totals(sum: "6,550,000,000,000 USD", average: "2,183,333,333,333.33 USD"))
        XCTAssertEqual(total.copies.map(\.title), ["Copy Sum", "Copy Average"])
        XCTAssertEqual(total.copies.map(\.value), ["6,550,000,000,000 USD", "2,183,333,333,333.33 USD"])
        let help = total.help()
        XCTAssertTrue(help.contains("Sum 6,550,000,000,000 USD"), help)
        XCTAssertTrue(help.contains("Average 2,183,333,333,333.33 USD"), help)
        XCTAssertTrue(help.contains("Control-click"), help)
        let failure = SelectionTotal(count: 2, leftOut: 0, outcome: .failure(reason: "Can’t add different currencies", detail: "Incompatible values"))
        XCTAssertTrue(failure.help().contains("Can’t add different currencies"), failure.help())
        XCTAssertTrue(failure.copies.isEmpty)

        // Narrower and narrower: the count goes first, then the average.
        XCTAssertEqual(total.layouts.map(SelectionTotal.text(of:)), [
            "3 lines · Sum 6,550,000,000,000 USD · Avg 2,183,333,333,333.33 USD",
            "Sum 6,550,000,000,000 USD · Avg 2,183,333,333,333.33 USD",
            "Sum 6,550,000,000,000 USD",
        ])
        XCTAssertEqual(failure.layouts.map(SelectionTotal.text(of:)), ["2 lines · Can’t add different currencies", "Can’t add different currencies"])
    }
}

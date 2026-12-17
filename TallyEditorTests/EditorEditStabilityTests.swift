import AppKit
import TallyEngine
import XCTest

/// Editing must not blank the results column or the syntax colors while the next
/// evaluation runs: unchanged lines keep their result and color in every frame.
@MainActor
final class EditorEditStabilityTests: XCTestCase {
    private let vietnamese = Locale(identifier: "vi_VN")
    private let document = [
        "// Chi phí tháng 3",
        "Tạm ứng: 150tr",
        "lương = 4,8 + 6",
        "Mình gửi bạn bảng tổng hợp chi phí nhé",
        "lương x 2",
        "100 + 25",
    ].joined(separator: "\n")

    func testInsertingANewlineKeepsResultsAndColorsOfUnchangedLines() throws {
        let editor = try LiveEditor(document: document, locale: vietnamese)
        let before = editor.snapshot()

        // Enter at the end of the first calculation line.
        editor.edit(at: editor.endOfLine(2)) { $0.insertNewline(nil) }
        try editor.assertStable(comparedTo: before, shiftedFrom: editor.endOfLine(2), by: 1)
    }

    func testTypingACharacterKeepsResultsAndColorsOfUnchangedLines() throws {
        let editor = try LiveEditor(document: document, locale: vietnamese)
        let before = editor.snapshot()

        // Typing inside a prose line above several results.
        let location = editor.endOfLine(3)
        editor.edit(at: location) { $0.insertText("!", replacementRange: $0.selectedRange()) }
        try editor.assertStable(comparedTo: before, shiftedFrom: location, by: 1)
    }

    func testDeletingTextKeepsResultsAndColorsOfUnchangedLines() throws {
        let editor = try LiveEditor(document: document, locale: vietnamese)
        let before = editor.snapshot()

        // Backspace at the end of the prose line.
        let location = editor.endOfLine(3)
        editor.edit(at: location) { $0.deleteBackward(nil) }
        try editor.assertStable(comparedTo: before, shiftedFrom: location, by: -1)
    }

    func testExternalReplacementOnlyReplacesTheChangedRange() throws {
        let editor = try LiveEditor(document: document, locale: vietnamese)
        let before = editor.snapshot()
        let storage = try XCTUnwrap(editor.view.textView.textStorage)

        var edited: NSRange?
        let observer = NotificationCenter.default.addObserver(
            forName: NSTextStorage.didProcessEditingNotification, object: storage, queue: nil
        ) { note in
            MainActor.assumeIsolated { edited = (note.object as? NSTextStorage)?.editedRange }
        }
        defer { NotificationCenter.default.removeObserver(observer) }

        // An undo or the other surface synchronizes the same edit as a whole string.
        let location = editor.endOfLine(2)
        var text = editor.view.textView.string
        text.insert("\n", at: String.Index(utf16Offset: location, in: text))
        editor.view.replaceDocument(with: text)
        editor.evaluateCurrentText()

        XCTAssertTrue(editor.view.textView.textStorage === storage)
        // Either side of the existing newline is the same edit; what matters is that it is one character.
        XCTAssertEqual(edited?.length, 1, "Only the inserted newline should be edited, not \(String(describing: edited))")
        XCTAssertTrue(edited.map { [location, location + 1].contains($0.location) } ?? false)
        editor.view.layoutSubtreeIfNeeded()
        try editor.assertStable(comparedTo: before, shiftedFrom: location, by: 1, alreadyEdited: true)
    }

    func testTypingOnAThousandLinesStaysFast() throws {
        var lines: [String] = []
        for index in 0..<1_000 {
            switch index % 4 {
            case 0: lines.append("Ghi chú \(index): chi tiết bảng tổng hợp thanh toán")
            case 1: lines.append("v\(index) = \(index),5 x 2")
            default: lines.append("\(index) + 1")
            }
        }
        let editor = try LiveEditor(document: lines.joined(separator: "\n"), locale: vietnamese, expectedResults: -1)
        editor.view.textView.setSelectedRange(NSRange(location: 10, length: 0))

        let start = ContinuousClock.now
        for index in 0..<200 {
            if index % 20 == 19 {
                editor.view.textView.insertNewline(nil)
            } else {
                editor.view.textView.insertText("1", replacementRange: editor.view.textView.selectedRange())
            }
            editor.view.layoutSubtreeIfNeeded()
        }
        let elapsed = ContinuousClock.now - start
        // Generous for a debug build: about 10 ms per keystroke including gutter layout.
        XCTAssertLessThan(elapsed, .seconds(2), "200 keystrokes took \(elapsed)")
        XCTAssertFalse(editor.snapshot().results.isEmpty)
    }
}

@MainActor
private final class LiveEditor {
    struct Snapshot {
        /// Result titles by the line offset they belong to.
        let results: [Int: String]
        let buttons: [Int: NSButton]
        /// Colored ranges of numbers, which every unchanged calculation line keeps.
        let numberColors: [NSRange]
    }

    let view = TallyEditorView()
    let coordinator = TallyEditor.Coordinator()
    let window: NSWindow
    let locale: Locale
    private let services: TallyEditor.Services

    init(document: String, locale: Locale, expectedResults: Int = 3) throws {
        self.locale = locale
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 720, height: 600), styleMask: [.titled], backing: .buffered, defer: true)
        window.contentView = view
        view.setFont(.monospacedSystemFont(ofSize: 15, weight: .regular))
        view.replaceDocument(with: document)
        coordinator.view = view
        view.textView.delegate = coordinator

        services = TallyEditor.Services(
            evaluator: TallyEvaluator(parser: TallyParser(locale: locale)),
            context: EvaluationContext(
                units: TallyUnits(), exchangeRates: NoRates(), dates: CalendarDateEvaluator(),
                clock: SystemEvaluationClock(), timeZones: SystemTimeZoneProvider()
            ),
            formatter: TallyFormatter(precision: 6)
        )
        coordinator.evaluate(document, using: services, locale: locale)
        waitForEvaluation()
        if expectedResults >= 0 { XCTAssertEqual(coordinatorResults(), expectedResults) }
    }

    deinit {
        MainActor.assumeIsolated { coordinator.stop() }
    }

    /// What `TallyEditor.updateNSView` does after a binding change.
    func evaluateCurrentText() {
        coordinator.evaluate(view.textView.string, using: services, locale: locale)
    }

    private func coordinatorResults() -> Int { snapshot().results.count }

    func endOfLine(_ number: Int) -> Int {
        let text = view.textView.string as NSString
        var start = 0
        for _ in 0..<number { start = NSMaxRange(text.lineRange(for: NSRange(location: start, length: 0))) }
        var end = 0
        text.getLineStart(nil, end: nil, contentsEnd: &end, for: NSRange(location: start, length: 0))
        return end
    }

    func edit(at location: Int, _ action: (NSTextView) -> Void) {
        view.textView.setSelectedRange(NSRange(location: location, length: 0))
        action(view.textView)
        // The frame drawn right after the keystroke, before the debounced evaluation publishes.
        view.layoutSubtreeIfNeeded()
    }

    func snapshot() -> Snapshot {
        view.layoutSubtreeIfNeeded()
        var results: [Int: String] = [:]
        var buttons: [Int: NSButton] = [:]
        let gutter = view.subviews.first { !($0 is NSScrollView) }!
        for button in gutter.subviews.compactMap({ $0 as? NSButton }) {
            let point = view.textView.convert(NSPoint(x: 20, y: button.frame.midY), from: gutter)
            let offset = lineStart(at: point)
            results[offset] = button.title
            buttons[offset] = button
        }
        return Snapshot(results: results, buttons: buttons, numberColors: numberColors())
    }

    func assertStable(
        comparedTo before: Snapshot, shiftedFrom location: Int, by delta: Int, alreadyEdited: Bool = false,
        file: StaticString = #filePath, line: UInt = #line
    ) throws {
        let shift: (Int) -> Int = { $0 >= location ? $0 + delta : $0 }
        let expectedResults = Dictionary(uniqueKeysWithValues: before.results.map { (shift($0.key), $0.value) })
        let expectedColors = before.numberColors.map { NSRange(location: shift($0.location), length: $0.length) }

        // Immediately after the edit: nothing blanked, everything moved with its line.
        let during = snapshot()
        XCTAssertEqual(during.results, expectedResults, "Results changed before evaluation finished", file: file, line: line)
        XCTAssertEqual(during.numberColors, expectedColors, "Colors changed before evaluation finished", file: file, line: line)

        // After evaluation: same values, and unchanged results keep their views.
        waitForEvaluation()
        let after = snapshot()
        XCTAssertEqual(after.results, expectedResults, file: file, line: line)
        XCTAssertEqual(after.numberColors, expectedColors, file: file, line: line)
        for (offset, button) in before.buttons {
            XCTAssertTrue(after.buttons[shift(offset)] === button, "Result at \(offset) was recreated", file: file, line: line)
        }
    }

    private func lineStart(at point: NSPoint) -> Int {
        let index = view.textView.characterIndexForInsertion(at: point)
        return (view.textView.string as NSString).lineRange(for: NSRange(location: index, length: 0)).location
    }

    private func numberColors() -> [NSRange] {
        guard let layout = view.textView.layoutManager, let storage = view.textView.textStorage else { return [] }
        var ranges: [NSRange] = []
        var index = 0
        while index < storage.length {
            var effective = NSRange()
            let color = layout.temporaryAttribute(.foregroundColor, atCharacterIndex: index, effectiveRange: &effective) as? NSColor
            if color == .systemBlue { ranges.append(effective) }
            index = max(NSMaxRange(effective), index + 1)
        }
        return ranges
    }

    private func waitForEvaluation() {
        let deadline = Date.now.addingTimeInterval(2)
        let expected = view.textView.string
        RunLoop.main.run(until: .now.addingTimeInterval(0.15))
        while Date.now < deadline, !coordinator.hasPublished(expected) {
            RunLoop.main.run(until: .now.addingTimeInterval(0.02))
        }
        view.layoutSubtreeIfNeeded()
    }

    private struct NoRates: ExchangeRateProviding {
        func rate(from: String, to: String) -> ExchangeRate? { nil }
    }
}

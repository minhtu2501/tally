import AppKit
import TallyEngine
import XCTest

/// Main-thread cost of one edit in a note of 1,000 lines. Prints the numbers; the limits are generous
/// for a debug build and only catch a return to whole-document work.
@MainActor
final class EditorEditTimingTests: XCTestCase {
    private static let document = (0..<1_000).map { index in
        switch index % 4 {
        case 0: "Ghi chú \(index): chi tiết bảng tổng hợp thanh toán"
        case 1: "v\(index) = \(index),5 x 2"
        default: "\(index) + 1"
        }
    }.joined(separator: "\n")

    func testEditingAThousandLines() throws {
        try measureEdits(in: Self.document, label: "1,000 lines")
    }

    /// Every Return at the top renumbers 250 references spread over the note.
    func testEditingAThousandLinesWithReferences() throws {
        let document = (0..<1_000).map { $0 % 4 == 3 ? "line\($0 - 1) * 2" : "\($0) + 1" }.joined(separator: "\n")
        try measureEdits(in: document, label: "1,000 lines, 250 references")
    }

    /// Fifty settle-up lines whose transfers each take several rows, so fifty lines have room made below them.
    func testEditingAndScrollingFiftySettleUpLinesOnSeveralRows() throws {
        let block = """
        Vé xe 1200000 #an
        Khách sạn 2400000 #minh
        Ăn tối 850000 #lan
        Cafe 150000 #hoa
        split #an #minh #lan #hoa #tuan
        Ghi chú: chi tiết bảng tổng hợp thanh toán
        """
        let document = Array(repeating: block, count: 50).joined(separator: "\n")
        try measureEdits(in: document, label: "50 settle-up lines on several rows") { view in
            let multiRow = Self.buttons(in: view).filter { $0.title.contains("\n") }
            XCTAssertFalse(multiRow.isEmpty, "The transfers should take several rows at this width")
        }
    }

    /// Laying out a long wrapped prose line costs about the same beside a settle-up line whose transfers
    /// take several rows as in a note without one.
    func testLayingOutALongProseLineBesideASettleUpLineOnSeveralRows() throws {
        let block = "Vé xe 1200000 #an\nKhách sạn 2400000 #minh\nĂn tối 850000 #lan\nCafe 150000 #hoa\n"
        let prose = "# " + String(repeating: "Mình gửi bạn bảng tổng hợp chi phí và kế hoạch thanh toán. ", count: 400)
        func layoutTime(_ settleUp: String) throws -> Duration {
            let document = block + settleUp + "\n" + prose
            let view = TallyEditorView()
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 620, height: 340), styleMask: [.titled], backing: .buffered, defer: true)
            window.isReleasedWhenClosed = false
            window.contentView = view
            view.setFont(.monospacedSystemFont(ofSize: 15, weight: .regular))
            view.replaceDocument(with: document)
            view.show(try presentation(of: document))
            view.layoutSubtreeIfNeeded()
            if settleUp.hasPrefix("split") {
                XCTAssertTrue(Self.buttons(in: view).contains { $0.title.contains("\n") }, "The transfers should take several rows")
            }
            let layout = try XCTUnwrap(view.textView.layoutManager), container = try XCTUnwrap(view.textView.textContainer)
            let line = (document as NSString).range(of: prose)
            var total = Duration.zero
            for _ in 0..<5 {
                layout.invalidateLayout(forCharacterRange: line, actualCharacterRange: nil)
                total += ContinuousClock().measure { layout.ensureLayout(for: container) }
            }
            return total / 5
        }
        let plain = try layoutTime("1 + 1")
        let beside = try layoutTime("split #an #minh #lan #hoa #tuan")
        print("TIMING long prose line, \((prose as NSString).length) UTF-16 units: without a split \(plain), beside a multi-row split \(beside)")
        XCTAssertLessThan(beside, plain * 2 + .milliseconds(10))
    }

    private static func buttons(in view: NSView) -> [NSButton] {
        view.subviews.flatMap { ($0 as? NSButton).map { [$0] } ?? buttons(in: $0) }
    }

    private func measureEdits(in document: String, label: String, check: ((TallyEditorView) -> Void)? = nil) throws {
        let view = TallyEditorView()
        let coordinator = TallyEditor.Coordinator()
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 720, height: 600), styleMask: [.titled], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.contentView = view
        view.setFont(.monospacedSystemFont(ofSize: 15, weight: .regular))
        coordinator.view = view
        view.textView.delegate = coordinator
        view.replaceDocument(with: document)
        view.show(try presentation(of: document))
        view.layoutSubtreeIfNeeded()
        view.textView.setSelectedRange(NSRange(location: 10, length: 0))
        check?(view)

        // A page at a time from the top to the bottom, then back.
        let clip = try XCTUnwrap(view.textView.enclosingScrollView).contentView
        let pages = Int(ceil(view.textView.frame.height / clip.bounds.height))
        var step = 0
        let scrolling = average(2 * pages) {
            let page = step < pages ? clip.bounds.height : -clip.bounds.height
            step += 1
            clip.scroll(to: clip.constrainBoundsRect(clip.bounds.offsetBy(dx: 0, dy: page)).origin)
            view.layoutSubtreeIfNeeded()
        }
        clip.scroll(to: .zero)
        view.layoutSubtreeIfNeeded()

        let typing = average(50) {
            view.textView.insertText("1", replacementRange: view.textView.selectedRange())
            view.layoutSubtreeIfNeeded()
        }
        let newline = average(50) {
            view.textView.insertNewline(nil)
            view.layoutSubtreeIfNeeded()
        }
        var publish = Duration.zero
        for _ in 0..<10 {
            view.textView.insertText("1 + 1\n", replacementRange: NSRange(location: 0, length: 0))
            let next = try presentation(of: view.textView.string)
            publish += ContinuousClock().measure {
                view.show(next)
                view.layoutSubtreeIfNeeded()
            }
        }
        publish /= 10
        // Undo, and edits made in the other window, arrive as a whole new text.
        let edited = view.textView.string
        coordinator.stop()
        let undo = ContinuousClock().measure {
            view.replaceDocument(with: document)
            view.layoutSubtreeIfNeeded()
        }
        XCTAssertEqual(view.textView.string, document)
        XCTAssertNotEqual(edited, document)
        check?(view)
        print("TIMING \(label): typing \(typing), Return \(newline), showing new results \(publish), undo \(undo), scrolling a page \(scrolling)")
        XCTAssertLessThan(undo, .milliseconds(400))
        XCTAssertLessThan(typing, .milliseconds(20))
        XCTAssertLessThan(newline, .milliseconds(40))
        XCTAssertLessThan(publish, .milliseconds(60))
        XCTAssertLessThan(scrolling, .milliseconds(30))
    }

    private func average(_ count: Int, _ body: () -> Void) -> Duration {
        ContinuousClock().measure { for _ in 0..<count { body() } } / count
    }

    private func presentation(of document: String) throws -> EditorPresentation {
        let locale = Locale(identifier: "vi_VN")
        let results = try TallyEvaluator(parser: TallyParser(locale: locale)).evaluate(document, context: EvaluationContext(
            units: TallyUnits(), exchangeRates: NoRates(), dates: CalendarDateEvaluator(),
            clock: SystemEvaluationClock(), timeZones: SystemTimeZoneProvider()
        ))
        return try EditorPresentation(results: results, formatter: TallyFormatter(precision: 6), locale: locale)
    }

    private struct NoRates: ExchangeRateProviding {
        func rate(from: String, to: String) -> ExchangeRate? { nil }
    }
}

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

    private func measureEdits(in document: String, label: String) throws {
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
        print("TIMING \(label): typing \(typing), Return \(newline), showing new results \(publish), undo \(undo)")
        XCTAssertLessThan(undo, .milliseconds(400))
        XCTAssertLessThan(typing, .milliseconds(20))
        XCTAssertLessThan(newline, .milliseconds(40))
        XCTAssertLessThan(publish, .milliseconds(60))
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

import AppKit
import TallyEngine
import XCTest

/// Main-thread cost of adding up a selection in a note of 1,000 lines. Prints the numbers; the limits are
/// generous for a debug build and only catch a return to evaluating the note on every selection change.
@MainActor
final class SelectionTotalTimingTests: XCTestCase {
    private static let document = (0..<1_000).map { index in
        switch index % 5 {
        case 0: "Ghi chú \(index): chi tiết bảng tổng hợp thanh toán"
        case 1: "Mục \(index): \(index),5 x 2 VND"
        case 4: "total"
        default: "\(index)K VND"
        }
    }.joined(separator: "\n")

    func testDraggingAndTypingWithASelectionInAThousandLines() async throws {
        let locale = Locale(identifier: "vi_VN")
        let counter = EvaluationCounter()
        let services = TallyEditor.Services(
            evaluator: CountingEvaluator(base: TallyEvaluator(parser: TallyParser(locale: locale)), counter: counter),
            context: context, formatter: TallyFormatter(precision: 6)
        )
        let view = TallyEditorView()
        let coordinator = TallyEditor.Coordinator()
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 720, height: 600), styleMask: [.titled], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.contentView = view
        view.setFont(.monospacedSystemFont(ofSize: 15, weight: .regular))
        coordinator.view = view
        view.textView.delegate = coordinator
        view.replaceDocument(with: Self.document)
        coordinator.update(using: services, locale: locale)
        view.show(try EditorPresentation(
            results: TallyEvaluator(parser: TallyParser(locale: locale)).evaluate(Self.document, context: context),
            formatter: TallyFormatter(precision: 6), locale: locale
        ))
        view.layoutSubtreeIfNeeded()
        defer { coordinator.stop() }
        // Let the evaluation that `update` started finish, then count only what selecting starts.
        try await Task.sleep(for: .milliseconds(400))
        let evaluations = counter.count

        let text = view.textView.string as NSString
        let starts = LineReference.lineStarts(in: text)
        // A drag from the top to the bottom: one selection change per line, and one more within each line.
        var steps: [NSRange] = []
        for line in 1..<starts.count {
            for back in [4, 1] where starts[line] - back > 0 {
                steps.append(NSRange(location: 0, length: starts[line] - back))
            }
        }
        var maximum = Duration.zero
        let drag = ContinuousClock().measure {
            for step in steps {
                let one = ContinuousClock().measure {
                    view.textView.setSelectedRange(step)
                    view.layoutSubtreeIfNeeded()
                }
                maximum = max(maximum, one)
            }
        } / steps.count
        let total = try XCTUnwrap(view.selectionTotal)
        XCTAssertEqual(total.count, 600)
        XCTAssertEqual(total.leftOut, 199)

        let selectAll = ContinuousClock().measure {
            view.textView.selectAll(nil)
            view.layoutSubtreeIfNeeded()
        }
        // The adding up alone, over every line, without the text view's own selection drawing.
        let totaling = try XCTUnwrap(view.selectionTotaling)
        let presentation = try EditorPresentation(
            results: TallyEvaluator(parser: TallyParser(locale: locale)).evaluate(Self.document, context: context),
            formatter: TallyFormatter(precision: 6), locale: locale
        )
        let addingUp = average(20) {
            let spans = SelectionTotaling.touched(presentation.results, lineStarts: starts, selections: [NSRange(location: 0, length: text.length)])
            XCTAssertEqual(totaling.total(of: presentation.results, in: spans)?.count, 600)
        }
        // Selecting alone never evaluates the note.
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertEqual(counter.count, evaluations)

        // Typing over a selection, then with the caret where the selection ended.
        view.textView.setSelectedRange(NSRange(location: starts[500], length: starts[520] - starts[500]))
        let typing = average(50) {
            view.textView.insertText("1", replacementRange: view.textView.selectedRange())
            view.layoutSubtreeIfNeeded()
        }
        // Until the results of the edited text are shown, the old amounts aren't.
        // The typed line wraps, and Shift-Down moves by rows.
        for _ in 0..<6 { view.textView.moveDownAndModifySelection(nil) }
        XCTAssertNil(view.selectionTotal)
        coordinator.stop()
        view.show(try EditorPresentation(
            results: TallyEvaluator(parser: TallyParser(locale: locale)).evaluate(view.textView.string, context: context),
            formatter: TallyFormatter(precision: 6), locale: locale
        ))
        XCTAssertNotNil(view.selectionTotal)
        // Shift-Down from the caret, one line at a time, adding up each time.
        let extend = average(50) {
            view.textView.moveDownAndModifySelection(nil)
            view.layoutSubtreeIfNeeded()
        }
        XCTAssertNotNil(view.selectionTotal)

        print("TIMING selection in 1,000 lines: drag step \(drag) (slowest \(maximum)), select all \(selectAll), adding up all lines \(addingUp), typing \(typing), Shift-Down \(extend)")
        XCTAssertLessThan(addingUp, .milliseconds(10))
        XCTAssertLessThan(drag, .milliseconds(20))
        XCTAssertLessThan(maximum, .milliseconds(150))
        XCTAssertLessThan(selectAll, .milliseconds(40))
        XCTAssertLessThan(typing, .milliseconds(20))
        XCTAssertLessThan(extend, .milliseconds(20))
    }

    private func average(_ count: Int, _ body: () -> Void) -> Duration {
        ContinuousClock().measure { for _ in 0..<count { body() } } / count
    }

    private var context: EvaluationContext {
        EvaluationContext(units: TallyUnits(), exchangeRates: NoRates(), dates: CalendarDateEvaluator(),
                          clock: SystemEvaluationClock(), timeZones: SystemTimeZoneProvider())
    }

    private struct NoRates: ExchangeRateProviding {
        func rate(from: String, to: String) -> ExchangeRate? { nil }
    }
}

private final class EvaluationCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var value = 0
    var count: Int { lock.withLock { value } }
    func increment() { lock.withLock { value += 1 } }
}

private struct CountingEvaluator: Evaluator {
    let base: TallyEvaluator
    let counter: EvaluationCounter

    func evaluate(_ document: String, context: EvaluationContext) throws -> [LineResult] {
        counter.increment()
        return try base.evaluate(document, context: context)
    }
}

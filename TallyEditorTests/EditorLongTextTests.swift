import AppKit
import TallyEngine
import XCTest

/// Layout checks for long prose and wrapped calculations in the real editor view.
/// The bundle compiles the editor sources directly, so it never launches Tally or touches its data.
@MainActor
final class EditorLongTextTests: XCTestCase {
    private let vietnamese = Locale(identifier: "vi_VN")
    private let sentence = "Mình gửi bạn bảng tổng hợp chi phí sửa nhà và kế hoạch thanh toán như này nhé, tăng 5% so với tháng 3. "
    private let wrappedCalculation = "chi = 3,2(sieuthi) + 5(xangxe) + 12(tiendien) + 8,4(tiennuoc) + 2,5(internet)"

    func testLongParagraphSoftWrapsInsideTheEditorColumn() throws {
        let paragraph = String(repeating: sentence, count: 8)
        let editor = try Editor(document: paragraph + "\n2 + 3", locale: vietnamese)

        XCTAssertFalse(editor.scrollView.hasHorizontalScroller)
        XCTAssertLessThanOrEqual(editor.textView.frame.width, editor.scrollView.contentSize.width + 0.5)
        XCTAssertGreaterThan(editor.fragments(forLine: 0).count, 3, "The paragraph should wrap onto several lines")

        // Every wrapped fragment ends before the results column starts.
        let gutterStart = editor.gutter.frame.minX
        for fragment in editor.fragments(forLine: 0) {
            XCTAssertLessThanOrEqual(editor.view.convert(fragment, from: editor.textView).maxX, gutterStart + 0.5)
        }
        XCTAssertLessThanOrEqual(editor.scrollView.frame.maxX, gutterStart + 0.5)
    }

    func testProseParagraphShowsNoResultAndNoErrorColor() throws {
        let document = [
            String(repeating: sentence, count: 6),
            "1. Các khoản đã thanh toán / tạm ứng (TU):",
            "Tạm ứng: 50.000đ",
            "Tiền điện: 1tr850 + 2tr400 + 350K + 150K = 4tr750",
            "2 + 3",
        ].joined(separator: "\n")
        let editor = try Editor(document: document, locale: vietnamese)

        XCTAssertEqual(editor.presentation.results.map(\.text), ["5"])
        XCTAssertFalse(editor.presentation.highlights.contains { $0.kind == .invalid })
        XCTAssertEqual(editor.resultButtons.map(\.title), ["5"])
    }

    func testResultAlignsWithFirstVisualLineOfAWrappedCalculation() throws {
        let document = wrappedCalculation + "\nchi x 2"
        let editor = try Editor(document: document, locale: vietnamese, width: 440)

        let first = editor.fragments(forLine: 0)
        XCTAssertGreaterThan(first.count, 1, "The calculation should wrap at this width")
        let buttons = editor.resultButtons.sorted { $0.title < $1.title }
        XCTAssertEqual(buttons.map(\.title), ["31,1", "62,2"])

        let anchor = editor.gutter.convert(first[0], from: editor.textView)
        let result = try XCTUnwrap(buttons.first { $0.title == "31,1" })
        XCTAssertEqual(result.frame.minY, anchor.minY, accuracy: 0.5)
        XCTAssertEqual(result.frame.height, anchor.height, accuracy: 0.5)

        // The next result sits on its own line, below every wrapped fragment of the first one.
        let next = try XCTUnwrap(buttons.first { $0.title == "62,2" })
        let nextAnchor = editor.gutter.convert(editor.fragments(forLine: 1)[0], from: editor.textView)
        XCTAssertEqual(next.frame.minY, nextAnchor.minY, accuracy: 0.5)
        XCTAssertFalse(next.frame.intersects(result.frame))
    }

    func testThousandLinesWithLongParagraphsStayNumberedAndFast() throws {
        var lines: [String] = []
        for index in 0..<1_000 {
            switch index % 10 {
            case 0: lines.append(String(repeating: sentence, count: 4))
            case 1: lines.append("Ghi chú \(index): \(index)tr")
            case 2: lines.append("value = \(index) x 2")
            default: lines.append("\(index) + 1")
            }
        }
        let document = lines.joined(separator: "\n")

        let start = ContinuousClock.now
        let editor = try Editor(document: document, locale: vietnamese)
        editor.layoutAll()
        let elapsed = ContinuousClock.now - start

        XCTAssertEqual(editor.results.count, 1_000)
        XCTAssertEqual(editor.results.map(\.line.number), Array(0..<1_000))
        XCTAssertEqual(editor.presentation.results.count, 900)
        XCTAssertFalse(editor.results.contains { if case .error = $0.kind { true } else { false } })
        // Generous bound for a debug build on CI; a regression to quadratic layout blows far past it.
        XCTAssertLessThan(elapsed, .seconds(5))
    }

    func testLongParagraphNoteAutosavesAndRestores() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "TallyEditorTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let suite = "TallyEditorTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let text = String(repeating: sentence, count: 400) + "\n2 + 3"
        let library = NoteLibrary(root: root, defaults: defaults)
        let note = try XCTUnwrap(library.selected)
        library.edit(note, text: text)
        XCTAssertFalse(library.hasUnsavedNotes)

        let restored = NoteLibrary(root: root, defaults: defaults)
        XCTAssertEqual(restored.selected?.text, text)
    }
}

@MainActor
private struct Editor {
    let view = TallyEditorView()
    let results: [LineResult]
    let presentation: EditorPresentation

    init(document: String, locale: Locale, width: CGFloat = 720, height: CGFloat = 900) throws {
        view.frame = NSRect(x: 0, y: 0, width: width, height: height)
        view.setFont(.monospacedSystemFont(ofSize: 15, weight: .regular))
        view.replaceDocument(with: document)
        let evaluator = TallyEvaluator(parser: TallyParser(locale: locale))
        results = try evaluator.evaluate(document, context: Self.context)
        presentation = try EditorPresentation(results: results, formatter: TallyFormatter(precision: 6), locale: locale)
        view.show(presentation)
        view.layoutSubtreeIfNeeded()
    }

    var scrollView: NSScrollView { view.subviews.compactMap { $0 as? NSScrollView }[0] }
    var gutter: NSView { view.subviews.first { !($0 is NSScrollView) }! }
    var textView: NSTextView { view.textView }
    var resultButtons: [NSButton] { gutter.subviews.compactMap { $0 as? NSButton } }

    func layoutAll() {
        textView.layoutManager?.ensureLayout(for: textView.textContainer!)
        view.layoutSubtreeIfNeeded()
    }

    /// Visual line fragments of one logical line, in text view coordinates.
    func fragments(forLine number: Int) -> [NSRect] {
        let layout = textView.layoutManager!
        let line = results[number].line
        let characters = NSRange(location: line.utf16Offset, length: max(1, line.text.utf16.count))
        let glyphs = layout.glyphRange(forCharacterRange: characters, actualCharacterRange: nil)
        var rects: [NSRect] = []
        layout.enumerateLineFragments(forGlyphRange: glyphs) { rect, _, _, _, _ in
            rects.append(rect.offsetBy(dx: textView.textContainerOrigin.x, dy: textView.textContainerOrigin.y))
        }
        return rects
    }

    static let context = EvaluationContext(
        units: TallyUnits(), exchangeRates: NoRates(), dates: CalendarDateEvaluator(),
        clock: SystemEvaluationClock(), timeZones: SystemTimeZoneProvider()
    )

    private struct NoRates: ExchangeRateProviding {
        func rate(from: String, to: String) -> ExchangeRate? { nil }
    }
}

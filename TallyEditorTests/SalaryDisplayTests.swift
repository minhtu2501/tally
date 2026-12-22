import AppKit
import TallyEngine
import XCTest

/// How `lương gross 30tr 1 phụ thuộc` shows in the editor, on hover, in references and in text exports.
@MainActor
final class SalaryDisplayTests: XCTestCase {
    private let vietnamese = Locale(identifier: "vi_VN")
    private let note = """
    Lương tháng 12
    lương gross 30tr 1 phụ thuộc
    lương net 25tr vùng 2
    line2 * 12
    Lương: 30tr
    """

    override func setUp() async throws { try await SettleUpRowsTests.loadSnapshot() }

    private func services() throws -> TallyEditor.Services {
        TallyServices.make(snapshot: try XCTUnwrap(SettleUpRowsTests.snapshot), precision: 6, numberLocale: vietnamese)
    }

    func testResultsAndHover() throws {
        let editor = try RowsEditor(note)
        let results = editor.presentation.results
        XCTAssertEqual(results.map(\.text), ["26.592.500 ₫", "28.491.620,11 ₫", "319.110.000 ₫", "30.000.000"])
        let detail = try XCTUnwrap(results[0].detail)
        XCTAssertTrue(detail.hasPrefix("Net salary from a gross of 30.000.000 ₫, 1 dependant, region I.\nGross: 30.000.000 ₫\n"), detail)
        XCTAssertTrue(detail.contains("\nPersonal income tax: −257.500 ₫ (5% × 5.150.000 ₫ = 257.500 ₫)\nNet: 26.592.500 ₫\n"), detail)
        // The editor's clock picks the rules, so only what every set says is checked here.
        XCTAssertTrue(detail.contains("\nRules in force from "), detail)
        XCTAssertTrue(detail.contains(", for a resident employee with a labour contract of three months or more.\nBasis: "
            + "PIT law 109/2025/QH15 art. 9–10; social insurance law 41/2024/QH15 art. 31(1)(đ) and 33(1)(a); "
            + "health insurance decree 188/2025/NĐ-CP art. 6(1)(a) and health insurance law art. 14(5); "
            + "unemployment insurance decree 374/2025/NĐ-CP art. 4 and employment law 74/2025/QH15 art. 34(2); "
            + "base salary decree 161/2026/NĐ-CP; regional minimum wages decree "), detail)
        XCTAssertTrue(detail.hasSuffix("\nEstimate: monthly salary, insurance on the full gross up to the caps, no allowances "
            + "or tax-exempt income, region I unless given."), detail)
        XCTAssertTrue(try XCTUnwrap(results[1].detail).hasPrefix("Gross salary for a net of 25.000.000 ₫, 0 dependants, region II."))
        // Lines that only use the value, and ordinary notes about a salary, have no breakdown.
        XCTAssertNil(results[2].detail)
        XCTAssertNil(results[3].detail)
        // The hover of the result button, and the selection sum, use the value.
        XCTAssertTrue(try editor.button(onLine: 1).toolTip?.hasPrefix(detail + "\n\nClick to reuse on a line below.") == true)
        XCTAssertEqual(results[0].value, .money(26_592_500, currencyCode: "VND"))
        XCTAssertFalse(results[0].isAggregate)
        // `line2` shows the net on hover.
        XCTAssertEqual(editor.presentation.references.first?.help, "Line 2: 26.592.500 ₫")
    }

    func testTextExportsShowTheValue() throws {
        let snapshot = NoteExportSnapshot(noteID: UUID(), title: "Lương", text: note, locale: vietnamese)
        let plain = try NoteExporter.export(snapshot: snapshot, services: services(), format: .plainText)
        XCTAssertTrue(plain.contains("lương gross 30tr 1 phụ thuộc  →  26.592.500 ₫\n"), plain)
        XCTAssertTrue(plain.contains("lương net 25tr vùng 2  →  28.491.620,11 ₫\n"), plain)
        XCTAssertTrue(plain.contains("line2 * 12  →  319.110.000 ₫\n"), plain)
        let markdown = try NoteExporter.export(snapshot: snapshot, services: services(), format: .markdown)
        XCTAssertTrue(markdown.contains("26.592.500 ₫"), markdown)
        XCTAssertFalse(markdown.contains("Social insurance"), markdown)
    }
}

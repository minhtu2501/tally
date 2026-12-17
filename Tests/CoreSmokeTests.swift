import TallyEngine
import XCTest

final class CoreSmokeTests: XCTestCase {
    func testPercentRatioPreservesOperandOrderAndDenominatorSpan() {
        let line = SourceLine(number: 1, utf16Offset: 4, text: "5 as a % of 20")
        let part = Expression(kind: .number(5, scale: .unscaled), range: .init(location: 0, length: 1))
        let whole = Expression(kind: .number(20, scale: .unscaled), range: .init(location: 12, length: 2))
        let ratio = Expression.Kind.percentRatio(part: part, whole: whole)

        XCTAssertNotEqual(ratio, .percentRatio(part: whole, whole: part))
        guard case let .percentRatio(_, denominator) = ratio else {
            return XCTFail("Expected a percent ratio")
        }
        XCTAssertEqual(line.documentRange(for: denominator.range), SourceRange(location: 16, length: 2))
    }

    func testEmptyDocumentHasOneLine() {
        XCTAssertEqual(SourceLine.split(""), [
            SourceLine(number: 0, utf16Offset: 0, text: ""),
        ])
    }

    func testMixedLineEndingsPreserveBlankLinesAndUTF16Offsets() {
        XCTAssertEqual(SourceLine.split("💡 + 1\r\n\n# Header\r\t \u{2028}last\u{2029}"), [
            SourceLine(number: 0, utf16Offset: 0, text: "💡 + 1"),
            SourceLine(number: 1, utf16Offset: 8, text: ""),
            SourceLine(number: 2, utf16Offset: 9, text: "# Header"),
            SourceLine(number: 3, utf16Offset: 18, text: "\t "),
            SourceLine(number: 4, utf16Offset: 21, text: "last"),
            SourceLine(number: 5, utf16Offset: 26, text: ""),
        ])
    }

    func testUTF16SpansTranslateToDocumentCoordinates() {
        let line = SourceLine(number: 1, utf16Offset: 6, text: "💡 + 1")
        XCTAssertEqual(line.documentRange(for: SourceRange(location: 3, length: 1)),
                       SourceRange(location: 9, length: 1))
    }

    func testThousandLineDocumentPreservesFinalLine() {
        let lines = SourceLine.split(String(repeating: "x\n", count: 999) + "last")
        XCTAssertEqual(lines.count, 1_000)
        XCTAssertEqual(lines.last, SourceLine(number: 999, utf16Offset: 1_998, text: "last"))
    }
}

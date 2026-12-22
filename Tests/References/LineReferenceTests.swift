import Foundation
import TallyEngine
import XCTest

/// `line3` reads the result of the note's third line.
final class LineReferenceTests: XCTestCase {
    private let vietnamese = Locale(identifier: "vi_VN")
    private let english = Locale(identifier: "en_US")

    func testReferencesReadLinesAbove() throws {
        XCTAssertEqual(try shown("100\n\nline1 * 2\nline3 + line1"), ["100", nil, "200", "300"])
        XCTAssertEqual(try shown("a = 7\nline1"), ["7", "7"])
        XCTAssertEqual(try shown("Rent: 900 + 100\nNửa: line1 / 2"), ["1,000", "500"])
        XCTAssertEqual(try shown("4\n6\ntotal\nline3 / 5"), ["4", "6", "10", "2"])
        XCTAssertEqual(try shown("10 #an\n#an total\nline2 x 3\nline02"), ["10", "10", "30", "10"])
    }

    func testReferencesCarryPrecisionUnitsAndCurrency() throws {
        XCTAssertEqual(try shown("10 / 3\nline1 * 3").last, "10")
        XCTAssertEqual(try evaluate("10 / 3\nline1")[1].kind, try evaluate("10 / 3")[0].kind)
        XCTAssertEqual(try shown("1 usd\n200 USD\nline2 + 10%\nline2 / 4\nline1 + line2\nline2 to VND\nline2 to usd", vietnamese),
                       ["1 USD", "200 USD", "220 USD", "50 USD", "201 USD", "5.223.978 ₫", "200 USD"])
        XCTAssertEqual(try shown("3 km\nline1 to m\nline1 + 500 m"), ["3 km", "3,000 m", "3.5 km"])
        XCTAssertEqual(try shown("4,8\n280.000\nline1 + line2", vietnamese).last, "280.004,8")
        XCTAssertEqual(try shown("4.8\n280,000\nline1 + line2").last, "280,004.8")
    }

    func testReferencesWithoutAResultExplainThemselvesQuietly() throws {
        for (note, reason) in [
            ("1\nline2", "Results can be reused on the lines below them."),
            ("line2\n5", "Results can be reused on the lines below them."),
            ("5\nline9 + 1", "Results can be reused on the lines below them."),
            ("5\nline0 * 2", "The line this used was deleted."),
            ("1 / 0\nline1", "Line 1 has no result."),
            ("# Trip\nline1 + 5", "Line 1 has no result."),
            ("5\nTổng: line0", "The line this used was deleted."),
        ] {
            let result = try evaluate(note).first { $0.emptyReason != nil }
            XCTAssertEqual(result?.kind, .comment, note)
            XCTAssertEqual(result?.emptyReason, reason, note)
        }
        XCTAssertEqual(try evaluate("5\nline0\nline2\nline3 + 1").map(\.emptyReason),
                       [nil, "The line this used was deleted.", "Line 2 has no result.", "Line 3 has no result."])
    }

    func testAnAssignedVariableWinsInTheWholeNote() throws {
        XCTAssertEqual(try shown("line3 = 5\n8\n9\nline3 * 2"), ["5", "8", "9", "10"])
        let early = try evaluate("1\nline1 + 1\nline1 = 5")
        guard case .error = early[1].kind else { return XCTFail("Reading a variable before it is set stays an error") }
        XCTAssertTrue(early.allSatisfy(\.references.isEmpty))
        XCTAssertEqual(try shown("1\nline1 = 9\nline01 + line1"), ["1", "9", "10"])
    }

    func testOtherWordsAreNotReferences() throws {
        for line in ["line", "Line1", "line1a", "line_1", "baseline1", "line99999999999999999999", "outline1 + 2"] {
            let results = try evaluate("5\n\(line)")
            XCTAssertTrue(results[1].references.isEmpty, line)
            if case .value = results[1].kind { XCTFail(line) }
        }
        for line in ["// line1", "line1: 5", "# see line1", "5 // line1", "xem line1 nhé", "5 (line1)", "5 #line1"] {
            XCTAssertTrue(try evaluate("5\n\(line)")[1].references.isEmpty, line)
        }
    }

    func testTaggedLinesCanEndWithAReference() throws {
        XCTAssertEqual(try shown("300\nĂn tối line1 #an\nline2 / 2 #an\n#an total").last, "450")
        XCTAssertEqual(try evaluate("300\nĂn tối line1")[1].kind, .comment)
    }

    func testReferenceTokens() throws {
        let result = try evaluate("5\n2 * line1 + tax")[1]
        XCTAssertEqual(result.tokens.map(\.kind), [.number, .operator, .reference, .operator, .identifier])
        XCTAssertEqual(result.references, [LineReference(target: 1, range: SourceRange(location: 4, length: 5))])
        // Half-typed and written-out sums are still tracked, so they never point at the wrong line later.
        for line in ["line1 +", "Rent: line1 *", "line1 + 2 = 7", "lương + line1 -", "mỗi người = line1 / 2"] {
            XCTAssertEqual(try evaluate("5\n" + line)[1].references.map(\.target), [1], line)
            XCTAssertTrue(try evaluate("5\n" + line)[1].tokens.contains { $0.kind == .reference }, line)
        }
    }

    // MARK: Following lines through edits

    func testReturnAroundTheSource() {
        assertEdit("1\n[]100\nline2", "\n", "1\n\n100\nline3")
        assertEdit("1\n  []100\nline2", "\n", "1\n  \n100\nline3")
        assertEdit("1\n100[]\nline2", "\n", "1\n100\n\nline2")
        assertEdit("1\n100 []+ 5\nline2", "\n", "1\n100 \n+ 5\nline2")
        assertEdit("1\n100\n[]line2", "\n", "1\n100\n\nline2")
        assertEdit("1\n100\nline2[]", "\n5", "1\n100\nline2\n5")
    }

    func testInsertingAndDeletingLinesAbove() {
        assertEdit("[]1\n100\nline2 + line1\nline3", "a\nb\nc\n", "a\nb\nc\n1\n100\nline5 + line4\nline6")
        assertEdit("1[]\n100\nline2 + line1", "\nb\nc", "1\nb\nc\n100\nline4 + line1")
        assertEdit("[1\n]100\nline2 / 2", "", "100\nline1 / 2")
        assertEdit("1\n[2\n3\n]100\nline4", "", "1\n100\nline2")
        assertEdit("1\n[2\n3\n]100\nline4", "x\n", "1\nx\n100\nline3")
        // Backspace joins the line above, or an empty line above the source.
        assertEdit("1[\n]2\n100\nline3", "", "12\n100\nline2")
        assertEdit("1\n[\n]100\nline3", "", "1\n100\nline2")
        assertEdit("[\n]100\nline2", "", "100\nline1")
    }

    func testDeletingTheSourceBreaksTheReference() {
        assertEdit("1\n[100\n]7\nline2 + line3 + line1", "", "1\n7\nline0 + line2 + line1")
        assertEdit("1[\n100]\n7\nline2 + line3", "", "1\n7\nline0 + line2")
        assertEdit("[1\n100\n7\n]line2 + line3", "", "line0 + line0")
        assertEdit("1[\n]100\nline2", "", "1100\nline0")
        assertEdit("[1\n100]\nline2", "5", "5\nline0")
        assertEdit("1\n\nline1 + line2[]", "\n", "1\n\nline1 + line2\n")
        // A broken reference stays broken.
        assertEdit("[]5\nline0", "1\n", "1\n5\nline0")
    }

    func testEditingTheSourceInPlaceKeepsTheReference() {
        assertEdit("1\n[100]\nline2", "250", "1\n250\nline2")
        assertEdit("1\n[100]\nline2", "", "1\n\nline2")
        assertEdit("1\n[100]\nline2", "2\n3", "1\n2\n3\nline2")
        assertEdit("[1\n1]00\nline2", "", "00\nline1")
    }

    func testDigitsCommentsAndVariablesWhenRenumbering() {
        let lines = (1...9).map(String.init).joined(separator: "\n")
        assertEdit("[]\(lines)\nline9 + line8", "0\n", "0\n\(lines)\nline10 + line9")
        assertEdit("[]5\nline1 // line1\nsee line1 here\nline1 = line1", "\n", "\n5\nline1 // line1\nsee line1 here\nline1 = line1")
        // `line2` is the user's variable, so the moved reference needs another spelling.
        assertEdit("[]5\nline1\nline2 = 9", "\n", "\n5\nline02\nline2 = 9")
        assertEdit("[5\n]line1\nline0 = 9", "", "line00\nline0 = 9")
        // References to lines that don't exist yet are left alone.
        assertEdit("[]5\nline40", "\n", "\n5\nline40")
        // Pasted text keeps what it says.
        assertEdit("5\nline1[]", "\nline1 * 2\nline2", "5\nline1\nline1 * 2\nline2")
        // Text typed against a reference makes it another word.
        assertEdit("5\nline1[]", "2\n", "5\nline12\n")
    }

    func testOtherLineBreaks() {
        assertEdit("1\r\n[]100\r\nline2", "\r\n", "1\r\n\r\n100\r\nline3")
        assertEdit("1\u{2028}[]100\u{2028}line2", "\n", "1\u{2028}\n100\u{2028}line3")
    }

    /// The line around any offset is the line `SourceLine.split` makes, for every line break it accepts.
    func testLineRangeAgreesWithSplitLines() {
        let pieces = ["", "1 + 1", "\n", "\r\n", "\r", "\n\r", "\u{0B}", "\u{0C}", "\u{85}", "\u{2028}", "\u{2029}", "nửa", "👩‍👩‍👧"]
        var seed: UInt64 = 11
        for _ in 0..<1_000 {
            var text = ""
            for _ in 0..<8 {
                seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
                text += pieces[Int(seed >> 33) % pieces.count]
            }
            let string = text as NSString
            let starts = SourceLine.split(text).map(\.utf16Offset)
            for offset in 0...string.length {
                let index = starts.lastIndex { $0 <= offset }!
                let end = index + 1 < starts.count ? starts[index + 1] : string.length
                XCTAssertEqual(LineReference.lineRange(at: offset, in: string), NSRange(location: starts[index], length: end - starts[index]),
                               "\(text.debugDescription) at \(offset)")
                XCTAssertEqual(LineReference.isLineStart(offset, in: string), starts.contains(offset), "\(text.debugDescription) at \(offset)")
                let contents = LineReference.lineContents(at: offset, in: string)
                XCTAssertEqual(string.substring(with: contents), SourceLine.split(text)[index].text, "\(text.debugDescription) at \(offset)")
                for length in 0...(string.length - offset) {
                    let covering = LineReference.lineRange(covering: NSRange(location: offset, length: length), in: string)
                    let last = length > 0 ? starts.lastIndex { $0 <= offset + length - 1 }! : index
                    let lastEnd = last + 1 < starts.count ? starts[last + 1] : string.length
                    XCTAssertEqual(covering, NSRange(location: starts[index], length: lastEnd - starts[index]), "\(text.debugDescription) \(offset)+\(length)")
                }
            }
        }
    }

    func testNameAvoidsTheUsersVariables() {
        XCTAssertEqual(LineReference.name(forLine: 3, in: "1\n2\n3"), "line3")
        XCTAssertEqual(LineReference.name(forLine: 3, in: "line3 = 4\nline03 = 1\n3"), "line003")
    }

    /// `[…]` marks the replaced range. Replays the edit, follows the references, and checks the text.
    private func assertEdit(_ marked: String, _ inserted: String, _ expected: String,
                            file: StaticString = #filePath, line: UInt = #line) {
        let start = (marked as NSString).range(of: "["), end = (marked as NSString).range(of: "]")
        let old = marked.replacingOccurrences(of: "[", with: "").replacingOccurrences(of: "]", with: "") as NSString
        let range = NSRange(location: start.location, length: end.location - 1 - start.location)
        let new = NSMutableString(string: old.replacingCharacters(in: range, with: inserted))
        if var tracker = LineReferenceTracker(text: old) {
            tracker.follow(replacing: range, in: old, with: inserted as NSString, giving: new)
            for change in tracker.changes.reversed() { new.replaceCharacters(in: change.range, with: change.text) }
        }
        XCTAssertEqual(new as String, expected, file: file, line: line)
    }

    private func evaluate(_ note: String, _ locale: Locale? = nil) throws -> [LineResult] {
        try TallyEvaluator(parser: TallyParser(locale: locale ?? english)).evaluate(note, context: VietnameseNotesEnvironment.context)
    }

    private func shown(_ note: String, _ locale: Locale? = nil) throws -> [String?] {
        try evaluate(note, locale).map { result in
            guard case let .value(value) = result.kind else { return nil }
            return TallyFormatter(precision: 6).format(value, locale: locale ?? english)
        }
    }
}

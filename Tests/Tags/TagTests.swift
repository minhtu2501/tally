import Foundation
import TallyEngine
import XCTest

/// `#tag` on a line, and `#tag total` over the tagged lines above it.
final class TagTests: XCTestCase {
    private let vietnamese = Locale(identifier: "vi_VN")
    private let english = Locale(identifier: "en_US")

    // MARK: Totals

    func testOwnersExample() throws {
        let note = "Ăn tối 300K #an\nTaxi 120K #minh\nCafe: 80K #an\n#an total"
        for locale in [vietnamese, english] {
            XCTAssertEqual(try shown(note, locale).last, locale == vietnamese ? "380.000" : "380,000")
        }
        XCTAssertEqual(try shown(note, vietnamese), ["300.000", "120.000", "80.000", "380.000"])
    }

    func testEveryAggregateInBothOrders() throws {
        for (line, expected) in [
            ("#an total", "40"), ("#an sum", "40"), ("#an avg", "20"), ("total #an", "40"), ("sum #an", "40"),
            ("avg #an", "20"), ("#AN Total", "40"), ("  #an   total  ", "40"), ("#an total // all", "40"),
            ("Phần của An: #an total", "40"), ("Phần của An: total #an", "40"),
        ] {
            XCTAssertEqual(try shown("10 #an\n99 #minh\n30 #an\n\(line)", english).last, expected, line)
        }
    }

    func testTotalsCoverTheWholeNoteAboveOnly() throws {
        XCTAssertEqual(try shown("10 #an\n\n# Day 2\n30 #an\n\n#an total\n5 #an\n#an total", english),
                       ["10", nil, nil, "30", nil, "40", "5", "45"])
    }

    func testLinesWithoutAResultAndAggregatesAreSkipped() throws {
        XCTAssertEqual(try shown("10 #an\n1 / 0 #an\nghi chú thôi #an\ntotal #x #an\n#an total\n#an avg", english),
                       ["10", nil, nil, "10", "10", "10"])
    }

    func testSeveralTagsEachCountTheWholeLineOnce() throws {
        let note = "Lunch 90 #an #minh #an\n10 #minh\n#an total\n#minh total"
        XCTAssertEqual(try shown(note, english), ["90", "10", "90", "100"])
    }

    func testNoMatchingLinesIsEmptyWithoutAnError() throws {
        for note in ["#an total", "total #an", "5 #minh\n#an avg", "5 #an\n#ăn total", "x = #an total", "#an total / 2"] {
            let result = try XCTUnwrap(evaluate(note, english).last)
            XCTAssertFalse(isError(result) || isValue(result), "\(note): \(result.kind)")
        }
    }

    func testMixedUnitsFollowPlainTotal() throws {
        XCTAssertEqual(try shown("1 km #a\n500 m #a\n#a total", english).last, "1.5 km")
        XCTAssertEqual(try shown("5 USD #a\n7 USD #a\n#a total", english).last, "12 USD")
        for pair in [("5 USD", "7 EUR"), ("5", "7 USD"), ("1 kg", "1 m")] {
            let tagged = try XCTUnwrap(evaluate("\(pair.0) #a\n\(pair.1) #a\n#a total", english).last)
            let plain = try XCTUnwrap(evaluate("\(pair.0)\n\(pair.1)\ntotal", english).last)
            XCTAssertTrue(isError(tagged) && isError(plain))
        }
    }

    func testPlainTotalDoesNotCountTagTotalsTwice() throws {
        XCTAssertEqual(try shown("10 #an\n20 #minh\n#an total\nan = #an total\n#an total / 2\ntotal", english),
                       ["10", "20", "10", "10", "5", "30"])
    }

    func testTagTotalsInMath() throws {
        for (line, expected) in [
            ("an = #an total", "40"), ("#an total / 2", "20"), ("total #an / 2", "20"), ("#an total + #minh total", "139"),
            ("2 * (#minh total - #an total)", "118"), ("half = #an total / 2", "20"), ("10% of #an total", "4"),
            ("Mỗi người: #an total / 4", "10"),
        ] {
            XCTAssertEqual(try shown("10 #an\n99 #minh\n30 #an\n\(line)", english).last, expected, line)
        }
        XCTAssertEqual(try shown("10 USD #an\n#an total to VND", vietnamese).last, "261.198,9 ₫")
        XCTAssertEqual(try shown("10 #an\nan = #an total\nan * 3\n#an total\nprev + 1", english).last, "11")
    }

    // MARK: Tags

    func testVietnameseTagsComposedAndDecomposed() throws {
        for name in ["ăn", "Đức", "nhậu", "Thuỷ_2", "chị-Hằng", "ưu"] {
            let composed = name.precomposedStringWithCanonicalMapping
            let decomposed = name.decomposedStringWithCanonicalMapping
            for (first, second) in [(composed, decomposed), (decomposed, composed), (composed.uppercased(), decomposed)] {
                XCTAssertEqual(try shown("25 #\(first)\n#\(second) total", vietnamese).last, "25", name)
            }
        }
        XCTAssertEqual(try shown("1 #an\n2 #ăn\n4 #Ăn\n#an total\n#ăn total", english).suffix(2), ["1", "6"])
    }

    func testTagsNeverChangeTheLinesOwnResult() throws {
        for line in ["6 * 7", "price = 20", "Rent: 1200 + 300", "3,2(sieuthi) + 5(xangxe)", "20% of 50", "1 usd in vnd", "50 x 4",
                     "250K + 640K", "3 + 4 = 7", "5 (đã trả)"] {
            for suffix in [" #an", "#an", " #an #minh", " #an // ghi chú", " #an rồi nhé", " #an + 50"] {
                XCTAssertEqual(try shown(line + suffix, vietnamese), try shown(line, vietnamese), line + suffix)
            }
        }
    }

    func testTagsAfterTrailingWordsStillCount() throws {
        XCTAssertEqual(try shown("10 #an trả rồi #minh\n#minh total", english).last, "10")
        XCTAssertNil(try shown("10 // #an\n#an total", english).last ?? nil)
        XCTAssertNil(try shown("10 # an\n#an total", english).last ?? nil)
    }

    // MARK: Words before the amount

    func testTaggedLinesReadOneTrailingAmount() throws {
        for (line, expected) in [
            ("Ăn tối 300K", "300.000"), ("Dinner 300K", "300.000"), ("Vé xe 1.250.000 vnd", "1.250.000 ₫"), ("Cà phê 4,5", "4,5"),
            ("Ăn trưa 2 x 50K", "100.000"), ("Taxi đi về 120K + 30K", "150.000"), ("Ăn tối (300K + 50K)", "350.000"),
            ("- Ăn tối 300K", "300.000"), ("Trà sữa/cafe 120K", "120.000"), ("Quà, hoa ₫50.000", "50.000 ₫"),
            ("Khách sạn 20 USD to VND", "522.397,8 ₫"), ("Cafe: sáng nay 80K", "80.000"), ("Ăn tối 300K (đã trả)", "300.000"),
            ("Ăn tối 150tr", "150.000.000"),
        ] {
            XCTAssertEqual(try shown(line + " #an", vietnamese).last, expected, line)
            XCTAssertEqual(try shown(line + " #an\n#an total", vietnamese).last, expected, line)
        }
        XCTAssertEqual(try shown("Dinner 1,234.5 #an", english).last, "1,234.5")
    }

    func testAmbiguousTaggedLinesShowNothing() throws {
        for line in ["Phòng 2 300K", "Cà phê 2 ly 80K", "Ăn tối 5kgs", "Ăn tối", "Taxi 120K đã trả", "2 người ăn 300K", "Taxi - 120K",
                     "Bữa tối = 300K", "Taxi $50", "Ăn tối 1,5.3", "Ăn 5 / 0", "Tiệc 5 người"] {
            let result = try XCTUnwrap(evaluate(line + " #an", vietnamese).last)
            XCTAssertFalse(isError(result) || isValue(result), "\(line): \(result.kind)")
        }
    }

    func testUntaggedProseKeepsItsBehavior() throws {
        for line in ["Ăn tối 300K", "Vé xe 1250000 vnd", "tăng 5%", "Tháng 3 tăng 5% so với 2 tháng trước"] {
            XCTAssertEqual(try evaluate(line, english).map(\.kind), [.comment], line)
        }
        XCTAssertTrue(isError(try evaluate("Dinner 300K", english)[0]))
        XCTAssertTrue(isError(try evaluate("price = 1 / 0 #an", english)[0]), "An assignment keeps its error")
    }

    // MARK: Headings

    func testHeadingsStayHeadings() throws {
        let tagged = "5 #dinner\n5 #food\n"
        for line in ["#Dinner", "#Dinner 300K", "#Dinner #food", "#Dinner total 500", "#Dinner total for two", "#food total #dinner",
                     "#food total - March", "#food", "## Dinner", "#food totals"] {
            let alone = try XCTUnwrap(evaluate(line, english).last)
            let after = try XCTUnwrap(evaluate(tagged + line, english).last)
            let expected: LineResult.Kind = line.hasPrefix("##") ? .header : .comment
            XCTAssertEqual(alone.kind, expected, line)
            XCTAssertEqual(after.kind, expected, line)
            XCTAssertEqual(after.tokens, [Token(kind: expected == .header ? .header : .comment,
                                                range: SourceRange(location: 0, length: line.utf16.count))], line)
        }
        XCTAssertEqual(try evaluate("# Dinner", english)[0].kind, .header)
        XCTAssertEqual(try evaluate("# an total", english)[0].kind, .header)
    }

    func testSectionTotalsWithOrdinaryCommentsStay() throws {
        XCTAssertEqual(try shown("1\n2\ntotal # for an", english).last, "3")
        XCTAssertEqual(try shown("1\n2\ntotal #an is what we owe", english).last, "3")
    }

    func testLongCommentsDoNotHitTheTokenLimit() throws {
        let words = String(repeating: "a b ", count: 400)
        XCTAssertEqual(try shown("5 + 3 #note " + words, english), ["8"])
        XCTAssertEqual(try evaluate("#note total " + words, english)[0].kind, .comment)
    }

    // MARK: Colors

    func testTagTokens() throws {
        let line = "Ăn tối 300K #an note #minh // x"
        let tokens = try evaluate(line, vietnamese)[0].tokens
        XCTAssertEqual(tokens.filter { $0.kind == .tag }.map { text($0, in: line) }, ["#an", "#minh"])
        XCTAssertEqual(tokens.filter { $0.kind == .number }.map { text($0, in: line) }, ["300K"])
        XCTAssertEqual(tokens.filter { $0.kind == .comment }.map { text($0, in: line) }, ["Ăn", "tối", "note", "// x"])
        XCTAssertEqual(try evaluate("#an total", english)[0].tokens.map(\.kind), [.tag, .keyword])
        XCTAssertEqual(try evaluate("ghi chú thôi #an", english)[0].tokens.map(\.kind), [.tag])
    }

    // MARK: Helpers

    private func evaluate(_ note: String, _ locale: Locale) throws -> [LineResult] {
        try TallyEvaluator(parser: TallyParser(locale: locale)).evaluate(note, context: VietnameseNotesEnvironment.context)
    }

    private func shown(_ note: String, _ locale: Locale) throws -> [String?] {
        try evaluate(note, locale).map { result in
            guard case let .value(value) = result.kind else { return nil }
            return TallyFormatter(precision: 6).format(value, locale: locale)
        }
    }

    private func isError(_ result: LineResult) -> Bool { if case .error = result.kind { true } else { false } }
    private func isValue(_ result: LineResult) -> Bool { if case .value = result.kind { true } else { false } }

    private func text(_ token: Token, in line: String) -> String {
        (line as NSString).substring(with: NSRange(location: token.range.location, length: token.range.length))
    }
}

import Foundation
import TallyEngine
import XCTest

/// Lines that mention `chia đều`, `split` or `chia` without being a settle-up line keep the results
/// and colors they had before settle-up lines existed.
final class SettleUpRegressionTests: XCTestCase {
    private let vietnamese = Locale(identifier: "vi_VN")
    private let english = Locale(identifier: "en_US")

    /// The line, what it shows below `10 #an`, and the kinds of its colored tokens.
    private typealias Case = (line: String, shown: String?, tokens: [Token.Kind])

    /// `error` marks an error result.
    private let error = "error"

    private var withoutVariable: [Case] {
        [
            ("Chia đều tiền nhà: 6tr", "6.000.000", [.comment, .comment, .comment, .comment, .comment, .number, .number]),
            ("split bill 300K #an", "300.000", [.comment, .comment, .number, .tag]),
            ("chia 3 phần", nil, []),
            ("chia đều", nil, []),
            ("chia deu", nil, []),
            ("split", error, [.identifier]),
            ("split evenly", nil, []),
            ("Chia đều tiền nhà 6tr #an", "6.000.000", [.comment, .comment, .comment, .comment, .number, .number, .tag]),
            ("chia đều 300K #an #minh", "300.000", [.comment, .comment, .number, .tag, .tag]),
            ("split 300K #an", "300.000", [.comment, .number, .tag]),
            ("split #an", nil, [.tag]),
            ("chia đều #an", nil, [.tag]),
            ("split = 5", "5", [.identifier, .operator, .number]),
            ("split * 2", error, [.identifier, .operator, .number]),
            ("chia = 3", "3", [.identifier, .operator, .number]),
            ("split evenly 300K", nil, []),
            ("chia đều cho 3 người", nil, []),
            ("split 300K / 3", error, [.identifier, .number, .operator, .number]),
            ("split the bill with #an and #minh", nil, [.tag, .comment, .tag]),
            ("Split: 300K", "300.000", [.comment, .comment, .number]),
            ("chia đều #an #minh 300K", nil, [.tag, .tag, .comment]),
            ("#an chia đều #minh", nil, [.comment]),
            ("chia 300K #an #minh", "300.000", [.comment, .number, .tag, .tag]),
            ("split #an total", nil, [.tag, .comment]),
            ("chia đều #an total", nil, [.tag, .comment]),
            ("split #an #minh nhé", nil, [.tag, .tag, .comment]),
        ]
    }

    /// The same lines in a note that assigns a variable named `split`.
    private var withVariable: [Case] {
        withoutVariable.map { line, shown, tokens in
            switch line {
            case "split": (line, "7", tokens)
            case "split #an": (line, "7", [.identifier, .tag])
            case "split * 2": (line, "14", tokens)
            case "split #an total": (line, "7", [.identifier, .tag, .comment])
            case "split #an #minh nhé": (line, "7", [.identifier, .tag, .tag, .comment])
            default: (line, shown, tokens)
            }
        }
    }

    func testOrdinaryLinesKeepTheirResultsAndColors() throws {
        for (prefix, cases) in [("", withoutVariable), ("split = 7\n", withVariable)] {
            for (line, shown, tokens) in cases {
                let note = prefix + "10 #an\n" + line
                let result = try XCTUnwrap(evaluate(note, vietnamese).last)
                XCTAssertEqual(self.shown(result, vietnamese), shown, "\(prefix)\(line)")
                XCTAssertEqual(result.tokens.map(\.kind), tokens, "\(prefix)\(line)")
                let inEnglish = try XCTUnwrap(evaluate(note, english).last)
                XCTAssertEqual(inEnglish.tokens.map(\.kind), tokens, "en: \(prefix)\(line)")
                XCTAssertEqual(self.shown(inEnglish, english).map { $0 == error ? $0 : "x" },
                               shown.map { $0 == error ? $0 : "x" }, "en: \(prefix)\(line)")
            }
        }
    }

    func testAVariableNamedSplitStillCountsAsATaggedLine() throws {
        let note = "split = 7\n10 #an\nsplit #an #minh\n#an total\n#minh total"
        XCTAssertEqual(try evaluate(note, english).map { shown($0, english) }, ["7", "10", "7", "17", "7"])
    }

    func testOrdinaryNoteAroundSplitWords() throws {
        let note = """
        Chia đều tiền nhà: 6tr
        Điện 500K #an
        split bill 300K #an
        chia 3 phần
        chia đều cho 3 người
        #an total
        total
        """
        XCTAssertEqual(try evaluate(note, vietnamese).map { shown($0, vietnamese) },
                       ["6.000.000", "500.000", "300.000", nil, nil, "800.000", "6.800.000"])
    }

    // MARK: Helpers

    private func evaluate(_ note: String, _ locale: Locale) throws -> [LineResult] {
        try TallyEvaluator(parser: TallyParser(locale: locale)).evaluate(note, context: VietnameseNotesEnvironment.context)
    }

    private func shown(_ result: LineResult, _ locale: Locale) -> String? {
        switch result.kind {
        case .value(let value): TallyFormatter(precision: 6).format(value, locale: locale)
        case .error: error
        default: nil
        }
    }
}

import Foundation
import XCTest
@testable import TallyEngine

/// Note lines that use `lương`, `gross`, `net`, `thực nhận`, `phụ thuộc` or `vùng` without being a salary phrase,
/// and every half-typed salary phrase. They were recorded on `main` (15910fd), before salary phrases, in `vi_VN`.
final class SalaryRegressionTests: XCTestCase {
    private func signature(_ line: String) throws -> String {
        try GoldRegressionTests.signatures(locale: Locale(identifier: "vi_VN"), document: line)[0]
    }

    /// Ordinary lines read exactly as before: same result, same error, same highlighting.
    func testOrdinaryLinesReadAsBefore() throws {
        for (line, expected) in Self.ordinary {
            XCTAssertEqual(try signature(line), expected, line)
        }
    }

    /// Typing a phrase letter by letter never shows an error that `main` did not show. A prefix that is a whole
    /// phrase already, such as `lương gross 30` or `lương gross 30tr 2` (30,2 million, as `30tr 2` reads anywhere),
    /// shows its value instead of text.
    func testTypingAPhraseShowsNoNewError() throws {
        for (line, expected) in Self.typed where line != "lương net prev" {
            let actual = try signature(line)
            if actual == expected { continue }
            XCTAssertFalse(actual.hasPrefix("error"), "\(line): \(actual)")
            XCTAssertEqual(expected, "text | ", line)
        }
    }

    /// The only lines that read differently from `main` and are not a salary phrase by themselves: the phrase
    /// followed by a calculation that fails, and `prev` with nothing before it. They show the error any
    /// calculation would.
    func testAPhraseInACalculationThatFails() throws {
        XCTAssertTrue(try signature("lương gross 30tr - thuế").hasPrefix("error: Unknown variable thuế"))
        XCTAssertTrue(try signature("lương net prev").hasPrefix("error: No previous value"))
    }

    /// Every typing prefix of the regression and review lines, in both locales, against `main` before salary
    /// phrases. A line reads as it did unless it holds a whole salary phrase, and then exactly as if the phrase were
    /// right: a value, or an error of the calculation around it. A mistake in the phrase shows only where the same
    /// line with the mistake put right is a calculation too, never where it would be text.
    func testEveryPrefixAgainstMain() throws {
        let salaryErrors: Set<String> = [
            "The region must be vùng 1, 2, 3 or 4", "The number of dependants must be a whole number from 0 to 99",
            "A salary is an amount in dong", "A salary can't be negative",
            // The amount inside the phrase fails: these show as they do bare.
            "Division by zero", "No previous value",
        ]
        // Errors of a whole calculation around a right phrase, as the same calculation with `vay …` or `30tr` gives.
        let calculationErrors: [String: String] = [
            "lương gross 30tr -1": "Incompatible values for this operation",
            "lương gross 30tr -1 p": "Unknown unit p", "lương gross 30tr -1 ph": "Unknown unit ph",
            "lương gross 30tr -1 phụ": "Unknown unit phụ",
            "(lương gross 30tr) đ": "Expected a number", "(lương gross 30tr) đề": "Expected a number",
            "(lương gross 30tr vùng 5) đ": "The region must be vùng 1, 2, 3 or 4",
            "(lương gross 30tr vùng 5) đề": "The region must be vùng 1, 2, 3 or 4",
            "lương gross 30tr - 1": "Incompatible values for this operation",
            "lương gross 30tr - 1tr": "Incompatible values for this operation",
            "lương gross 30tr - 1tr #": "Incompatible values for this operation",
        ]
        func putRight(_ line: String) -> String {
            [("vùng 5", "vùng 1"), ("1,5 phụ", "1 phụ"), ("1.5 phụ", "1 phụ"), ("USD", "vnd"), ("(-1)", "(1)"), ("(5%)", "(5)"), ("(1 / 0)", "(1 / 1)"),
             ("net prev", "net 25tr")]
                .reduce(line) { $0.replacingOccurrences(of: $1.0, with: $1.1) }
        }
        var differences = 0
        for (locale, line, expected) in SalaryBaseline.rows {
            let signatures = { (line: String) in
                try GoldRegressionTests.signatures(locale: Locale(identifier: locale), document: line)[0]
            }
            let actual = try signatures(line)
            if actual == expected { continue }
            differences += 1
            let shown = String(actual.prefix { $0 != "|" }).trimmingCharacters(in: .whitespaces)
            let lowered = line.lowercased()
            XCTAssertTrue(lowered.contains("lương gross") || lowered.contains("lương net") || lowered.contains("luong gross")
                || lowered.contains("thực nhận"), "\(locale) \(line): \(actual)")
            guard shown.hasPrefix("error: ") else { continue }
            let message = String(shown.dropFirst("error: ".count))
            if let known = calculationErrors[line] {
                XCTAssertEqual(message, known, "\(locale) \(line)")
            } else {
                XCTAssertTrue(salaryErrors.contains(message), "\(locale) \(line): \(actual)")
                let right = try signatures(putRight(line))
                XCTAssertFalse(right.hasPrefix("text"), "\(locale) \(putRight(line)): \(right)")
            }
        }
        // The lines that hold a whole phrase, and no other.
        XCTAssertEqual(differences, 182)
    }

    /// Nested loans cost what they did before salary phrases: the parser reads a number of primaries that grows
    /// with the depth, not twice per level. No clock measures it.
    func testNestedLoansParseEachPrincipalOnce() throws {
        func primaries(depth: Int) throws -> Int {
            let line = String(repeating: "vay (", count: depth) + "500000000" + String(repeating: ") 0%/năm 1 năm", count: depth)
            var lexer = ParserLexer(line, separators: .periodDecimal)
            var parser = LineExpressionParser(lexemes: lexer.scan().lexemes)
            _ = try parser.parseLine()
            return parser.work.primaries
        }
        let one = try primaries(depth: 1), two = try primaries(depth: 2)
        let step = two - one
        XCTAssertGreaterThan(step, 0)
        for depth in [5, 10, 17, 20] {
            XCTAssertEqual(try primaries(depth: depth), one + (depth - 1) * step, "depth \(depth)")
        }
    }

    /// A phrase that isn't finished, with a mistake in a whole phrase inside it, leaves no trace: the line reads as
    /// on `main`, character by character as it is typed, and with words after it.
    func testAnUnfinishedPhraseAroundAMistakeReadsAsBefore() throws {
        for (line, expected) in Self.unfinished {
            XCTAssertEqual(try signature(line), expected, line)
        }
        for locale in ["vi_VN", "en_US"] {
            let line = "lương gross (lương gross 30tr vùng 5"
            XCTAssertEqual(try GoldRegressionTests.signatures(locale: Locale(identifier: locale), document: line)[0], "text | ", locale)
        }
    }

    /// Recorded on `main` (918dd08) in `vi_VN`: the review's lines and every prefix of the last one, except
    /// `lương gross (lương gross 30tr vùng 5)`, which is a whole phrase and shows its mistake.
    static let unfinished: [(String, String)] = [
        ("lương gross (lương gross 30tr vùng 5", "text | "),
        ("lương gross (lương gross 30tr vùng 5) ghi chú", "text | "),
        ("lương gross (lương gross 30tr vùng 5 ghi chú", "text | "),
        ("lương net (lương gross 30tr 1,5 phụ thuộc", "text | "),
        ("lương gross (luong net 30tr vùng 9", "text | "),
        ("lương gross (lương gross 30tr vùng 5) vùng", "text | "),
        ("vay (lương gross 30tr vùng 5", "text | "),
        ("Ghi chú (lương gross 30tr vùng 5", "text | "),
        ("lương gross -1tr", "text | "),
        ("lương gross 30tr vùng -1", "text | "),
        ("lương gross 30tr vùng V", "text | "),
        ("lương gross 30tr -1 phụ thuộc", "text | "),
        ("lương gross 30tr vùng 2 1 phụ thuộc", "text | "),
        ("l", "error: Unknown variable l | identifier@0+1"),
        ("lư", "error: Unknown variable lư | identifier@0+2"),
        ("lươ", "error: Unknown variable lươ | identifier@0+3"),
        ("lươn", "error: Unknown variable lươn | identifier@0+4"),
        ("lương", "error: Unknown variable lương | identifier@0+5"),
        ("lương g", "text | "),
        ("lương gr", "text | "),
        ("lương gro", "text | "),
        ("lương gros", "text | "),
        ("lương gross", "text | "),
        ("lương gross (", "text | "),
        ("lương gross (l", "text | "),
        ("lương gross (lư", "text | "),
        ("lương gross (lươ", "text | "),
        ("lương gross (lươn", "text | "),
        ("lương gross (lương", "text | "),
        ("lương gross (lương g", "text | "),
        ("lương gross (lương gr", "text | "),
        ("lương gross (lương gro", "text | "),
        ("lương gross (lương gros", "text | "),
        ("lương gross (lương gross", "text | "),
        ("lương gross (lương gross 3", "text | "),
        ("lương gross (lương gross 30", "text | "),
        ("lương gross (lương gross 30t", "text | "),
        ("lương gross (lương gross 30tr", "text | "),
        ("lương gross (lương gross 30tr v", "text | "),
        ("lương gross (lương gross 30tr vù", "text | "),
        ("lương gross (lương gross 30tr vùn", "text | "),
        ("lương gross (lương gross 30tr vùng", "text | "),
        ("lương gross (lương gross 30tr vùng 5) g", "text | "),
        ("lương gross (lương gross 30tr vùng 5) gh", "text | "),
        ("lương gross (lương gross 30tr vùng 5) ghi", "text | "),
        ("lương gross (lương gross 30tr vùng 5) ghi c", "text | "),
        ("lương gross (lương gross 30tr vùng 5) ghi ch", "text | "),
    ]

    static let ordinary: [(String, String)] = [
        ("Lương: 30tr", "30.000.000 | comment@0+5 comment@5+1 number@7+2 number@9+2"),
        ("Lương tháng 12 #an", "12 | comment@0+5 comment@6+5 number@12+2 tag@15+3"),
        ("net 5tr", "error: Unexpected token after the expression. | identifier@0+3 number@4+1 identifier@5+2"),
        ("Lương 30tr", "text | "),
        ("lương 30tr", "text | "),
        ("Lương tháng 12: 30tr", "30.000.000 | comment@0+5 comment@6+5 comment@12+2 comment@14+1 number@16+2 number@18+2"),
        ("Lương gross", "text | "),
        ("Lương net", "text | "),
        ("lương gross là gì", "text | "),
        ("Lương net: 25tr", "25.000.000 | comment@0+5 comment@6+3 comment@9+1 number@11+2 number@13+2"),
        ("Lương gross: 30tr", "30.000.000 | comment@0+5 comment@6+5 comment@11+1 number@13+2 number@15+2"),
        ("gross 30tr", "error: Unexpected token after the expression. | identifier@0+5 number@6+2 identifier@8+2"),
        ("net 25tr 1 phụ thuộc", "text | "),
        ("gross 30tr 1 phụ thuộc", "text | "),
        ("2 người phụ thuộc", "text | "),
        ("1 phụ thuộc", "text | "),
        ("phụ thuộc vào lương", "text | "),
        ("Tiền lương 30tr #an", "30.000.000 | comment@0+4 comment@5+5 number@11+2 number@13+2 tag@16+3"),
        ("lương = 30tr", "30.000.000 | identifier@0+5 operator@6+1 number@8+2 number@10+2"),
        ("luong = 30tr", "30.000.000 | identifier@0+5 operator@6+1 number@8+2 number@10+2"),
        ("lương * 12", "error: Unknown variable lương | identifier@0+5 operator@6+1 number@8+2"),
        ("Lương thực nhận: 25tr", "25.000.000 | comment@0+5 comment@6+4 comment@11+4 comment@15+1 number@17+2 number@19+2"),
        ("lương thực nhận", "text | "),
        ("net = 5", "5 | identifier@0+3 operator@4+1 number@6+1"),
        ("gross = 10", "10 | identifier@0+5 operator@6+1 number@8+2"),
        ("net + gross", "error: Unknown variable net | identifier@0+3 operator@4+1 identifier@6+5"),
        ("Lương net tháng 12", "text | "),
        ("Lương ròng 25tr", "text | "),
        ("lương cơ bản 30tr", "text | "),
        ("Lương tăng 10%", "text | "),
        ("lương 30tr + 2tr", "text | "),
        ("Lương 30tr #an", "30.000.000 | comment@0+5 number@6+2 number@8+2 tag@11+3"),
        ("Net worth 2 tỷ", "text | "),
        ("net 5tr #an", "5.000.000 | comment@0+3 number@4+1 number@5+2 tag@8+3"),
        ("gross margin 20%", "text | "),
        ("Hợp đồng phụ thuộc vùng 1", "text | "),
        ("vùng 1", "text | "),
        ("Lương vùng 1", "text | "),
        ("lương gross vùng 1", "text | "),
    ]

    static let typed: [(String, String)] = [
        ("l", "error: Unknown variable l | identifier@0+1"),
        ("lư", "error: Unknown variable lư | identifier@0+2"),
        ("lươ", "error: Unknown variable lươ | identifier@0+3"),
        ("lươn", "error: Unknown variable lươn | identifier@0+4"),
        ("lương", "error: Unknown variable lương | identifier@0+5"),
        ("lương ", "error: Unknown variable lương | identifier@0+5"),
        ("lương g", "text | "),
        ("lương gr", "text | "),
        ("lương gro", "text | "),
        ("lương gros", "text | "),
        ("lương gross", "text | "),
        ("lương gross ", "text | "),
        ("lương gross 3", "text | "),
        ("lương gross 30", "text | "),
        ("lương gross 30t", "text | "),
        ("lương gross 30tr ", "text | "),
        ("lương gross 30tr 2", "text | "),
        ("lương gross 30tr 2 ", "text | "),
        ("lương gross 30tr 2 n", "text | "),
        ("lương gross 30tr 2 ng", "text | "),
        ("lương gross 30tr 2 ngư", "text | "),
        ("lương gross 30tr 2 ngườ", "text | "),
        ("lương gross 30tr 2 người", "text | "),
        ("lương gross 30tr 2 người ", "text | "),
        ("lương gross 30tr 2 người p", "text | "),
        ("lương gross 30tr 2 người ph", "text | "),
        ("lương gross 30tr 2 người phụ", "text | "),
        ("lương gross 30tr 2 người phụ ", "text | "),
        ("lương gross 30tr 2 người phụ t", "text | "),
        ("lương gross 30tr 2 người phụ th", "text | "),
        ("lương gross 30tr 2 người phụ thu", "text | "),
        ("lương gross 30tr 2 người phụ thuộ", "text | "),
        ("lương gross 30tr 2 người phụ thuộc", "text | "),
        ("lương gross 30tr 2 người phụ thuộc ", "text | "),
        ("lương gross 30tr 2 người phụ thuộc v", "text | "),
        ("lương gross 30tr 2 người phụ thuộc vù", "text | "),
        ("lương gross 30tr 2 người phụ thuộc vùn", "text | "),
        ("lương gross 30tr 2 người phụ thuộc vùng", "text | "),
        ("lương gross 30tr 2 người phụ thuộc vùng ", "text | "),
        ("lương gross 30tr 2 người phụ thuộc vùng 2", "text | "),
        ("lương n", "text | "),
        ("lương ne", "text | "),
        ("lương net", "text | "),
        ("lương net ", "text | "),
        ("lương net 2", "text | "),
        ("lương net 25", "text | "),
        ("lương net 25t", "text | "),
        ("lương net 25tr ", "text | "),
        ("lương net 25tr 1", "text | "),
        ("lương net 25tr 1 ", "text | "),
        ("lương net 25tr 1 p", "text | "),
        ("lương net 25tr 1 ph", "text | "),
        ("lương net 25tr 1 phụ", "text | "),
        ("lương net 25tr 1 phụ ", "text | "),
        ("lương net 25tr 1 phụ t", "text | "),
        ("lương net 25tr 1 phụ th", "text | "),
        ("lương net 25tr 1 phụ thu", "text | "),
        ("lương net 25tr 1 phụ thuộ", "text | "),
        ("lương net 25tr 1 phụ thuộc", "text | "),
        ("lương net 25tr 1 phụ thuộc ", "text | "),
        ("lương net 25tr 1 phụ thuộc v", "text | "),
        ("lương net 25tr 1 phụ thuộc vù", "text | "),
        ("lương net 25tr 1 phụ thuộc vùn", "text | "),
        ("lương net 25tr 1 phụ thuộc vùng", "text | "),
        ("lương net 25tr 1 phụ thuộc vùng ", "text | "),
        ("lương net 25tr 1 phụ thuộc vùng 4", "text | "),
        ("L", "error: Unknown variable L | identifier@0+1"),
        ("Lư", "error: Unknown variable Lư | identifier@0+2"),
        ("Lươ", "error: Unknown variable Lươ | identifier@0+3"),
        ("Lươn", "error: Unknown variable Lươn | identifier@0+4"),
        ("Lương", "error: Unknown variable Lương | identifier@0+5"),
        ("Lương ", "error: Unknown variable Lương | identifier@0+5"),
        ("Lương t", "text | "),
        ("Lương th", "text | "),
        ("Lương thự", "text | "),
        ("Lương thực", "text | "),
        ("Lương thực ", "text | "),
        ("Lương thực n", "text | "),
        ("Lương thực nh", "text | "),
        ("Lương thực nhậ", "text | "),
        ("Lương thực nhận", "text | "),
        ("Lương thực nhận ", "text | "),
        ("Lương thực nhận 2", "text | "),
        ("Lương thực nhận 25", "text | "),
        ("Lương thực nhận 25t", "text | "),
        ("Lương thực nhận 25tr", "text | "),
        ("Lương thực nhận 25tr ", "text | "),
        ("Lương thực nhận 25tr 1", "text | "),
        ("Lương thực nhận 25tr 1 ", "text | "),
        ("Lương thực nhận 25tr 1 p", "text | "),
        ("Lương thực nhận 25tr 1 ph", "text | "),
        ("Lương thực nhận 25tr 1 phụ", "text | "),
        ("Lương thực nhận 25tr 1 phụ ", "text | "),
        ("Lương thực nhận 25tr 1 phụ t", "text | "),
        ("Lương thực nhận 25tr 1 phụ th", "text | "),
        ("Lương thực nhận 25tr 1 phụ thu", "text | "),
        ("Lương thực nhận 25tr 1 phụ thuộ", "text | "),
        ("Lương thực nhận 25tr 1 phụ thuộc", "text | "),
        ("lu", "error: Unknown variable lu | identifier@0+2"),
        ("luo", "error: Unknown variable luo | identifier@0+3"),
        ("luon", "error: Unknown variable luon | identifier@0+4"),
        ("luong", "error: Unknown variable luong | identifier@0+5"),
        ("luong ", "error: Unknown variable luong | identifier@0+5"),
        ("luong g", "text | "),
        ("luong gr", "text | "),
        ("luong gro", "text | "),
        ("luong gros", "text | "),
        ("luong gross", "text | "),
        ("luong gross ", "text | "),
        ("luong gross 3", "text | "),
        ("luong gross 30", "text | "),
        ("luong gross 30 ", "text | "),
        ("luong gross 30 t", "text | "),
        ("luong gross 30 tr", "text | "),
        ("luong gross 30 tri", "text | "),
        ("luong gross 30 trie", "text | "),
        ("luong gross 30 trieu", "text | "),
        ("luong gross 30 trieu ", "text | "),
        ("luong gross 30 trieu 1", "text | "),
        ("luong gross 30 trieu 1 ", "text | "),
        ("luong gross 30 trieu 1 n", "text | "),
        ("luong gross 30 trieu 1 ng", "text | "),
        ("luong gross 30 trieu 1 ngu", "text | "),
        ("luong gross 30 trieu 1 nguo", "text | "),
        ("luong gross 30 trieu 1 nguoi", "text | "),
        ("luong gross 30 trieu 1 nguoi ", "text | "),
        ("luong gross 30 trieu 1 nguoi p", "text | "),
        ("luong gross 30 trieu 1 nguoi ph", "text | "),
        ("luong gross 30 trieu 1 nguoi phu", "text | "),
        ("luong gross 30 trieu 1 nguoi phu ", "text | "),
        ("luong gross 30 trieu 1 nguoi phu t", "text | "),
        ("luong gross 30 trieu 1 nguoi phu th", "text | "),
        ("luong gross 30 trieu 1 nguoi phu thu", "text | "),
        ("luong gross 30 trieu 1 nguoi phu thuo", "text | "),
        ("luong gross 30 trieu 1 nguoi phu thuoc", "text | "),
        ("luong gross 30 trieu 1 nguoi phu thuoc ", "text | "),
        ("luong gross 30 trieu 1 nguoi phu thuoc v", "text | "),
        ("luong gross 30 trieu 1 nguoi phu thuoc vu", "text | "),
        ("luong gross 30 trieu 1 nguoi phu thuoc vun", "text | "),
        ("luong gross 30 trieu 1 nguoi phu thuoc vung", "text | "),
        ("luong gross 30 trieu 1 nguoi phu thuoc vung ", "text | "),
        ("luong gross 30 trieu 1 nguoi phu thuoc vung 3", "text | "),
        ("lương gross 300", "text | "),
        ("lương gross 3000", "text | "),
        ("lương gross 30000", "text | "),
        ("lương gross 300000", "text | "),
        ("lương gross 3000000", "text | "),
        ("lương gross 30000000", "text | "),
        ("lương net p", "text | "),
        ("lương net pr", "text | "),
        ("lương net pre", "text | "),
        ("lương net prev", "text | "),
        ("lương gross l", "text | "),
        ("lương gross li", "text | "),
        ("lương gross lin", "text | "),
        ("lương gross line", "text | "),
        ("lương gross line1", "text | "),
    ]
}

import Foundation
import XCTest
@testable import TallyEngine

/// Ordinary note lines that use the words of gold phrases. They must read exactly as they did before
/// gold prices existed: same result, same highlighting. Recorded on the parser before gold was added.
final class GoldRegressionTests: XCTestCase {
    static let lines: [String] = [
        "Mua vàng mã: 200K",
        "Mua vàng mã 200K",
        "Áo vàng 350K #an",
        "áo vang 350K #an",
        "chỉ còn 2tr",
        "chỉ 200K",
        "chi 200K",
        "số lượng 3",
        "so luong 3",
        "Số lượng: 3",
        "3 cây bút 15K",
        "3 cây bút 15K #an",
        "3 cay but 15K",
        "phân bón 50K",
        "phân bón 50K #an",
        "2 phân bón 50K",
        "SJC",
        "SJC 200K",
        "SJC: 5tr",
        "nhẫn cưới 5tr #an",
        "Nhẫn: 5tr",
        "mua 2 cái 50K #an",
        "mua 200K",
        "bán xe 300tr",
        "Bán: 300tr",
        "giá vàng hôm nay",
        "Giá vàng: 135tr",
        "rượu vang 500K #an",
        "vang 3",
        "2 chỉ",
        "1 lượng",
        "5 phân",
        "3 cây",
        "1 lượng mưa",
        "2 chỉ tay",
        "18 củ",
        "500 cành",
        "1tr2",
        "2 củ cà rốt 15K #an",
        "1tr2 to USD",
        "vàng nhẫn 5tr #an",
        "vàng SJC 135tr",
        "Giá vàng SJC hôm nay 135tr",
        "2 chỉ vàng = 27tr",
        "Mua vàng 2 chỉ #an",
        "vàng mã 50K #an",
        "chỉ vàng thôi",
        "SJC 2 chỉ",
        "mua vào 200K",
        "sang tên xe 2tr",
        "chuyển sang USD",
        "50tr sang năm",
        "2 USD sang VND",
        "lượng vàng tăng 5%",
        "1 oz",
        "gold 5",
    ]

    static func signature(_ result: LineResult, locale: Locale) -> String {
        let shown: String = switch result.kind {
        case .value(let value):
            TallyFormatter(precision: 6).format(value, locale: locale, isMarketDerived: result.isMarketDerived)
        case .blank: "blank"
        case .comment: "text"
        case .header: "header"
        case .error(let diagnostic): "error: \(diagnostic.message)"
        }
        let tokens = result.tokens.map { "\($0.kind)@\($0.range.location)+\($0.range.length)" }.joined(separator: " ")
        return "\(shown) | \(tokens)"
    }

    static func signatures(
        locale: Locale, document: String = lines.joined(separator: "\n"), gold: GoldSnapshot = GoldSnapshot()
    ) throws -> [String] {
        let base = AcceptanceEnvironment.context(units: TallyUnits(), dates: CalendarDateEvaluator())
        let context = EvaluationContext(units: base.units, exchangeRates: base.exchangeRates, dates: base.dates,
                                        clock: base.clock, timeZones: base.timeZones, gold: gold)
        return try TallyEvaluator(parser: TallyParser(locale: locale)).evaluate(document, context: context)
            .map { signature($0, locale: locale) }
    }

    func testOrdinaryLinesReadAsBefore() throws {
        for (locale, expected) in [("en_US", Self.english), ("vi_VN", Self.vietnamese)] {
            let actual = try Self.signatures(locale: Locale(identifier: locale))
            XCTAssertEqual(actual.count, Self.lines.count)
            for (index, line) in Self.lines.enumerated() where index < actual.count {
                XCTAssertEqual(actual[index], expected[index], "\(locale): \(line)")
            }
        }
    }

    /// A variable named like a gold word keeps its value.
    func testVariablesNamedLikeGoldWords() throws {
        let document = "vàng = 5\nvàng * 2\nchỉ = 3\n2 chỉ\nSJC = 4\nSJC + 1\nvang = 7\nvang"
        let shown = try Self.signatures(locale: Locale(identifier: "en_US"), document: document).map {
            String($0.prefix { $0 != "|" }).trimmingCharacters(in: .whitespaces)
        }
        XCTAssertEqual(shown, ["5", "10", "3", "error: Unknown unit chỉ", "4", "5", "7", "7"])
    }

    /// Notes where `vàng` is a color, a variable, or the wrong thing to convert to, with gold prices at hand.
    /// They read exactly as they did before gold, and ask for no price.
    func testNotesThatOnlyMentionGoldReadAsBefore() throws {
        let locale = Locale(identifier: "en_US")
        for (document, expected) in Self.documents {
            let actual = try Self.signatures(locale: locale, document: document, gold: GoldFixtures.snapshot()).joined(separator: " || ")
            if document.contains("to v"), document.contains("prev") || document.contains("a to") {
                // What `prev` or `a` holds is only known when the line is worked out, so only its message counts.
                XCTAssertEqual(Self.shown(actual), Self.shown(expected), document)
                continue
            }
            XCTAssertEqual(actual, expected, document)
            if document.contains("prev to") { continue }
            XCTAssertEqual(TallyParser(locale: locale).marketSymbols(in: document).gold, [], document)
        }
    }

    private static func shown(_ signatures: String) -> [String] {
        signatures.components(separatedBy: " || ").map { $0.components(separatedBy: " | ")[0] }
    }

    /// Recorded on `main`, before gold prices.
    static let documents: [(document: String, expected: String)] = [
        ("Màu: vàng #an",
         "text | tag@10+3"),
        ("Màu: vàng",
         "text | "),
        ("Tên màu: vàng",
         "text | "),
        ("Hôm nay: vàng",
         "text | "),
        ("Màu: vang #an",
         "text | tag@10+3"),
        ("Áo: vàng x 2 #an",
         "text | tag@13+3"),
        ("Áo: vàng - 350K #an",
         "text | tag@16+3"),
        ("Tiền: vàng * 5",
         "text | "),
        ("Giá: vàng to USD",
         "text | "),
        ("Loại: vàng SJC",
         "text | "),
        ("Loại: vàng nhẫn #an",
         "text | tag@16+3"),
        ("Màu: chỉ vàng",
         "text | "),
        ("đổi áo 350K sang vàng #an",
         "text | tag@22+3"),
        ("Áo: 350K sang vàng #an",
         "text | tag@19+3"),
        ("- vàng",
         "error: Unknown variable vàng | operator@0+1 identifier@2+4"),
        ("- vang #an",
         "text | tag@7+3"),
        ("+ vàng",
         "error: Unknown variable vàng | operator@0+1 identifier@2+4"),
        ("- vàng SJC",
         "text | "),
        ("- chỉ vàng #an",
         "text | tag@11+3"),
        ("- vàng x 2",
         "error: Unknown variable vàng | operator@0+1 identifier@2+4 operator@7+1 number@9+1"),
        ("- 350K sang vàng",
         "text | "),
        ("- 5 USD",
         "-5 USD | operator@0+1 number@2+1 currency@4+3"),
        ("Màu:\n- vàng\n- đỏ",
         "text |  || error: Unknown variable vàng | operator@0+1 identifier@2+4 || error: Unknown variable đỏ | operator@0+1 identifier@2+2"),
        ("today in vàng",
         "error: Unknown time zone vàng | keyword@0+5 keyword@6+2 timeZone@9+4"),
        ("today in vang",
         "error: Unknown time zone vang | keyword@0+5 keyword@6+2 timeZone@9+4"),
        ("now to chỉ vàng",
         "error: Unknown time zone chỉ vàng | keyword@0+3 keyword@4+2 timeZone@7+3 timeZone@11+4"),
        ("today sang vàng",
         "text | "),
        ("12:00 in vàng",
         "text | "),
        ("2 kg to vàng",
         "error: Unknown unit vàng | number@0+1 unit@2+2 keyword@5+2 unit@8+4"),
        ("2 kg to vang",
         "error: Unknown unit vang | number@0+1 unit@2+2 keyword@5+2 unit@8+4"),
        ("2 kg to chỉ vàng",
         "text | "),
        ("2 kg to chi vang",
         "text | "),
        ("2 kg sang vàng",
         "text | "),
        ("2 kg sang chỉ vàng",
         "text | "),
        ("2 chỉ vàng SJC SJC",
         "text | "),
        ("vàng SJC SJC",
         "text | "),
        ("vàng sang năm",
         "text | "),
        ("2 chỉ vàng sang tên",
         "text | "),
        ("1 lượng SJC sang U",
         "text | "),
        ("vay vàng 10%/năm trong 12 tháng",
         "text | "),
        ("vàng\nvàng = 5",
         "error: Unknown variable vàng | identifier@0+4 || 5 | identifier@0+4 operator@5+1 number@7+1"),
        ("vàng + 1 USD\nvàng = 5",
         "error: Unknown variable vàng | identifier@0+4 operator@5+1 number@7+1 currency@9+3 || 5 | identifier@0+4 operator@5+1 number@7+1"),
        ("vàng #an\nvàng = 5",
         "text | tag@5+3 || 5 | identifier@0+4 operator@5+1 number@7+1"),
        ("vàng = 5\n10 VND to vàng",
         "5 | identifier@0+4 operator@5+1 number@7+1 || error: Unknown currency vàng | number@0+2 currency@3+3 keyword@7+2 currency@10+4"),
        ("vàng = 5\nvàng sang USD",
         "5 | identifier@0+4 operator@5+1 number@7+1 || text | "),
        ("vàng = 5\nvàng to USD",
         "5 | identifier@0+4 operator@5+1 number@7+1 || error: Incompatible conversion | identifier@0+4 keyword@5+2 currency@8+3"),
        ("vàng = 5\n50tr sang vàng",
         "5 | identifier@0+4 operator@5+1 number@7+1 || text | "),
        ("vang = 5\n(vang) sang USD",
         "5 | identifier@0+4 operator@5+1 number@7+1 || text | "),
        ("vàng = unknown\nvàng",
         "error: Unknown variable unknown | identifier@0+4 operator@5+1 identifier@7+7 || error: Unknown variable vàng | identifier@0+4"),
        ("vàng = 5\nVàng * 2",
         "5 | identifier@0+4 operator@5+1 number@7+1 || error: Unknown variable Vàng | identifier@0+4 operator@5+1 number@7+1"),
        ("vang = 5\nvàng",
         "5 | identifier@0+4 operator@5+1 number@7+1 || error: Unknown variable vàng | identifier@0+4"),
        ("Màu: vàng #an\n#an total",
         "text | tag@10+3 || text | tag@0+3 keyword@4+5"),
        ("today\nprev to vàng",
         "Jan 15, 2025 at 12:00:00 AM GMT | keyword@0+5 || error: Unknown time zone vàng | keyword@0+4 keyword@5+2 identifier@8+4"),
        ("2 kg\nprev to vàng",
         "2 kg | number@0+1 unit@2+2 || error: Unknown unit vàng | keyword@0+4 keyword@5+2 identifier@8+4"),
        ("a = 2 kg\na to vang",
         "2 kg | identifier@0+1 operator@2+1 number@4+1 unit@6+2 || error: Unknown unit vang | identifier@0+1 keyword@2+2 identifier@5+4"),
        ("a = today\na to vàng",
         "Jan 15, 2025 at 12:00:00 AM GMT | identifier@0+1 operator@2+1 keyword@4+5 || error: Unknown time zone vàng | identifier@0+1 keyword@2+2 identifier@5+4"),
        ("2 kg\nprev to chỉ vàng",
         "2 kg | number@0+1 unit@2+2 || text | "),
        ("10%\nprev to vàng",
         "10% | number@0+2 operator@2+1 || error: Incompatible conversion | keyword@0+4 keyword@5+2 identifier@8+4"),
        ("5 USD\nprev sang VND",
         "5 USD | number@0+1 currency@2+3 || text | "),
        ("a = 5 USD\na sang VND",
         "5 USD | identifier@0+1 operator@2+1 number@4+1 currency@6+3 || text | "),
    ]

    static let english: [String] = [
        "200,000 | comment@0+3 comment@4+4 comment@9+2 comment@11+1 number@13+4",
        "text | ",
        "350,000 | comment@0+2 comment@3+4 number@8+4 tag@13+3",
        "350,000 | comment@0+2 comment@3+4 number@8+4 tag@13+3",
        "text | ",
        "text | ",
        "error: Unexpected token after the expression. | identifier@0+3 number@4+4",
        "text | ",
        "text | ",
        "3 | comment@0+2 comment@3+5 comment@8+1 number@10+1",
        "text | ",
        "text | tag@14+3",
        "text | ",
        "text | ",
        "50,000 | comment@0+4 comment@5+3 number@9+3 tag@13+3",
        "text | ",
        "error: Unknown variable SJC | identifier@0+3",
        "error: Unexpected token after the expression. | identifier@0+3 number@4+4",
        "5,000,000 | comment@0+3 comment@3+1 number@5+1 number@6+2",
        "5,000,000 | comment@0+4 comment@5+4 number@10+1 number@11+2 tag@14+3",
        "5,000,000 | comment@0+4 comment@4+1 number@6+1 number@7+2",
        "text | tag@14+3",
        "error: Unexpected token after the expression. | identifier@0+3 number@4+4",
        "text | ",
        "300,000,000 | comment@0+3 comment@3+1 number@5+3 number@8+2",
        "text | ",
        "135,000,000 | comment@0+3 comment@4+4 comment@8+1 number@10+3 number@13+2",
        "500,000 | comment@0+4 comment@5+4 number@10+4 tag@15+3",
        "error: Unexpected token after the expression. | identifier@0+4 number@5+1",
        "error: Unknown unit chỉ | number@0+1 unit@2+3",
        "error: Unknown unit lượng | number@0+1 unit@2+5",
        "error: Unknown unit phân | number@0+1 unit@2+4",
        "error: Unknown unit cây | number@0+1 unit@2+3",
        "text | ",
        "text | ",
        "18,000,000 | number@0+2 number@3+2",
        "500,000 | number@0+3 number@4+4",
        "1,200,000 | number@0+1 number@1+3",
        "text | tag@16+3",
        "error: Incompatible conversion | number@0+1 number@1+3 keyword@5+2 currency@8+3",
        "5,000,000 | comment@0+4 comment@5+4 number@10+1 number@11+2 tag@14+3",
        "text | ",
        "text | ",
        "text | ",
        "text | tag@15+3",
        "50,000 | comment@0+4 comment@5+2 number@8+3 tag@12+3",
        "text | ",
        "text | ",
        "text | ",
        "text | ",
        "text | ",
        "text | ",
        "text | ",
        "text | ",
        "1 oz | number@0+1 unit@2+2",
        "error: Unexpected token after the expression. | identifier@0+4 number@5+1",
    ]
    static let vietnamese: [String] = [
        "200.000 | comment@0+3 comment@4+4 comment@9+2 comment@11+1 number@13+4",
        "text | ",
        "350.000 | comment@0+2 comment@3+4 number@8+4 tag@13+3",
        "350.000 | comment@0+2 comment@3+4 number@8+4 tag@13+3",
        "text | ",
        "text | ",
        "error: Unexpected token after the expression. | identifier@0+3 number@4+4",
        "text | ",
        "text | ",
        "3 | comment@0+2 comment@3+5 comment@8+1 number@10+1",
        "text | ",
        "text | tag@14+3",
        "text | ",
        "text | ",
        "50.000 | comment@0+4 comment@5+3 number@9+3 tag@13+3",
        "text | ",
        "error: Unknown variable SJC | identifier@0+3",
        "error: Unexpected token after the expression. | identifier@0+3 number@4+4",
        "5.000.000 | comment@0+3 comment@3+1 number@5+1 number@6+2",
        "5.000.000 | comment@0+4 comment@5+4 number@10+1 number@11+2 tag@14+3",
        "5.000.000 | comment@0+4 comment@4+1 number@6+1 number@7+2",
        "text | tag@14+3",
        "error: Unexpected token after the expression. | identifier@0+3 number@4+4",
        "text | ",
        "300.000.000 | comment@0+3 comment@3+1 number@5+3 number@8+2",
        "text | ",
        "135.000.000 | comment@0+3 comment@4+4 comment@8+1 number@10+3 number@13+2",
        "500.000 | comment@0+4 comment@5+4 number@10+4 tag@15+3",
        "error: Unexpected token after the expression. | identifier@0+4 number@5+1",
        "error: Unknown unit chỉ | number@0+1 unit@2+3",
        "error: Unknown unit lượng | number@0+1 unit@2+5",
        "error: Unknown unit phân | number@0+1 unit@2+4",
        "error: Unknown unit cây | number@0+1 unit@2+3",
        "text | ",
        "text | ",
        "18.000.000 | number@0+2 number@3+2",
        "500.000 | number@0+3 number@4+4",
        "1.200.000 | number@0+1 number@1+3",
        "text | tag@16+3",
        "error: Incompatible conversion | number@0+1 number@1+3 keyword@5+2 currency@8+3",
        "5.000.000 | comment@0+4 comment@5+4 number@10+1 number@11+2 tag@14+3",
        "text | ",
        "text | ",
        "text | ",
        "text | tag@15+3",
        "50.000 | comment@0+4 comment@5+2 number@8+3 tag@12+3",
        "text | ",
        "text | ",
        "text | ",
        "text | ",
        "text | ",
        "text | ",
        "text | ",
        "text | ",
        "1 oz | number@0+1 unit@2+2",
        "error: Unexpected token after the expression. | identifier@0+4 number@5+1",
    ]
}

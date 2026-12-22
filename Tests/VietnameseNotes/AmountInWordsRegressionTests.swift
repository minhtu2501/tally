import Foundation
import XCTest
@testable import TallyEngine

/// Note lines that use the words `bằng` and `chữ`, or a half-typed `bằng chữ`. They must read exactly as they
/// did before amounts in words existed: same result, same error, same highlighting.
final class AmountInWordsRegressionTests: XCTestCase {
    func testOrdinaryAndHalfTypedLinesReadAsBefore() throws {
        for (line, expected) in Self.lines {
            let actual = try GoldRegressionTests.signatures(locale: Locale(identifier: "vi_VN"), document: line)
            XCTAssertEqual(actual, [expected], line)
            // English reads them the same way, apart from the separators of the numbers it shows.
            let english = try GoldRegressionTests.signatures(locale: Locale(identifier: "en_US"), document: line)
            let shown = expected.components(separatedBy: " | ")
            XCTAssertEqual(english, [shown[0].replacingOccurrences(of: ".", with: ",") + " | " + shown[1]], line)
        }
    }

    /// Typing a line that ends in `bằng chữ` up to its last letter never shows words, nor does typing on.
    func testOnlyTheWholePhraseShowsWords() throws {
        for line in ["1250000 bằng chữ", "1tr2 bang chu", "Tổng cộng: 1250000 bằng chữ", "x = 5 USD bằng chữ", "5\nprev bằng chữ",
                     "5\ntotal bằng chữ", "5 #an\n#an total bằng chữ", "(300K + 80K) * 2 bằng chữ"] {
            XCTAssertNotNil(try AmountInWordsTests.results(line).last?.words, line)
            for length in 1..<line.count {
                let typed = String(line.prefix(length))
                XCTAssertNil(try AmountInWordsTests.results(typed).last?.words, typed)
            }
            for more in ["i", " in hoa", " ký", " số 5", " + 1", " bằng chữ"] {
                XCTAssertNil(try AmountInWordsTests.results(line + more).last?.words, line + more)
            }
        }
    }

    /// Complete phrases whose value has no words. On `main` they were text; now they show their value, as
    /// they would without `bằng chữ` (`AmountInWordsTests`).
    static let nowShowTheirValue = ["today bằng chữ", "2026-12-21 bằng chữ", "1000000000000000000 bằng chữ", "100 in bằng chữ",
                                    "5 kg bằng chữ", "50% bằng chữ"]

    /// Recorded on `main`, before amounts in words, in `vi_VN`.
    static let lines: [(line: String, expected: String)] = [
        ("Viết bằng chữ in hoa", "text | "),
        ("Thanh toán bằng thẻ 200K", "text | "),
        ("Số tiền bằng chữ: một triệu đồng", "text | "),
        ("Số tiền bằng chữ: 1250000", "1.250.000 | comment@0+2 comment@3+4 comment@8+4 comment@13+3 comment@16+1 number@18+7"),
        ("Số tiền bằng chữ:", "text | "),
        ("Số tiền bằng chữ: ...", "text | "),
        ("bằng nhau 300K", "text | "),
        ("bằng chữ", "text | "),
        ("Bằng chữ", "text | "),
        ("bang chu", "text | "),
        ("Bằng chữ: 5tr", "5.000.000 | comment@0+4 comment@5+3 comment@8+1 number@10+1 number@11+2"),
        ("Viết bằng chữ", "text | "),
        ("viet bang chu", "text | "),
        ("Viết số 5 bằng chữ", "text | "),
        ("Viết số 5 bằng chữ #an", "text | tag@19+3"),
        ("Ghi số tiền 300K bằng chữ", "text | "),
        ("Ghi số tiền 300K bằng chữ #an", "text | tag@26+3"),
        ("Ăn tối 300K bằng chữ #an", "text | tag@21+3"),
        ("Mua bằng tiền mặt 200K", "text | "),
        ("Trả bằng thẻ 200K #an", "200.000 | comment@0+3 comment@4+4 comment@9+3 number@13+4 tag@18+3"),
        ("Trả bằng chữ tín 200K #an", "200.000 | comment@0+3 comment@4+4 comment@9+3 comment@13+3 number@17+4 tag@22+3"),
        ("300K bằng thẻ", "text | "),
        ("300K bằng", "error: Unknown unit bằng | number@0+4 unit@5+4"),
        ("300K bang", "error: Unknown unit bang | number@0+4 unit@5+4"),
        ("300K bằng chữ ký", "text | "),
        ("300K bằng chữ in hoa", "text | "),
        ("300K bằng chữ hoa #an", "text | tag@18+3"),
        ("1250000 bằng", "error: Unknown unit bằng | number@0+7 unit@8+4"),
        ("1250000 bằng chữ số", "text | "),
        ("1250000 bằng c", "text | "),
        ("5 bằng 5", "text | "),
        ("5 bằng", "error: Unknown unit bằng | number@0+1 unit@2+4"),
        ("chữ", "error: Unknown variable chữ | identifier@0+3"),
        ("bằng", "error: Unknown variable bằng | identifier@0+4"),
        ("chữ 5", "text | "),
        ("5 chữ", "error: Unknown unit chữ | number@0+1 unit@2+3"),
        ("5 chữ bằng 200K", "text | "),
        ("bằng = 5", "5 | identifier@0+4 operator@5+1 number@7+1"),
        ("chữ = 5", "5 | identifier@0+3 operator@4+1 number@6+1"),
        ("bằng * 2", "error: Unknown variable bằng | identifier@0+4 operator@5+1 number@7+1"),
        ("3 + 4 = 7 bằng chữ", "text | "),
        ("1tr2 = 1200000 bằng chữ", "text | "),
        ("now in bằng chữ", "error: Unknown time zone bằng chữ | keyword@0+3 keyword@4+2 timeZone@7+4 timeZone@12+3"),
        ("today in bang chu", "error: Unknown time zone bang chu | keyword@0+5 keyword@6+2 timeZone@9+4 timeZone@14+3"),
        ("100 USD in bằng chữ", "text | "),
        ("100 USD to bằng chữ", "text | "),
        ("in bằng chữ", "text | "),
        ("// 5 bằng chữ", "text | comment@0+13"),
        ("# 5 bằng chữ", "header | header@0+12"),
        ("# Viết bằng chữ", "header | header@0+15"),
        ("5 #an bằng chữ", "5 | number@0+1 tag@2+3 comment@6+8"),
        ("5 // bằng chữ", "5 | number@0+1 comment@2+11"),
        ("1tr2 (bằng chữ)", "1.200.000 | number@0+1 number@1+3 comment@5+1 comment@6+4 comment@11+3 comment@14+1"),
        ("Số: bằng chữ", "text | "),
        ("Số tiền (bằng chữ): 1tr2", "1.200.000 | comment@0+2 comment@3+4 comment@8+1 comment@9+4 comment@14+3 comment@17+1 comment@18+1 number@20+1 number@21+3"),
        ("chia đều #an #minh bằng chữ", "text | tag@9+3 tag@13+5 comment@19+8"),
        ("split bằng chữ", "text | "),
        ("bằng cấp 2tr", "text | "),
        ("Bằng lái xe 1tr5", "text | "),
        ("Bằng lái: 1tr5", "1.500.000 | comment@0+4 comment@5+3 comment@8+1 number@10+1 number@11+3"),
        ("bằng lái 1tr5 #an", "1.500.000 | comment@0+4 comment@5+3 number@9+1 number@10+3 tag@14+3"),
        ("5 kg bằng", "text | "),
        ("5 kg bằng nhau", "text | "),
        ("Ghi rõ bằng chữ và bằng số", "text | "),
        ("Hợp đồng: viết bằng chữ", "text | "),
        ("Hợp đồng: ghi 5tr bằng chữ và số", "text | "),
        ("Viết 2 trang bằng chữ #an", "text | tag@22+3"),
        ("Ghi 5 lần bằng chữ", "text | "),
        ("xem line3 bằng chữ nhé", "text | "),
        ("Tổng bằng chữ", "text | "),
        ("Tong bang chu", "text | "),
        ("tổng tiền bằng chữ", "text | "),
        ("5 marbles bằng chữ", "text | "),
        ("5 trang bằng chữ", "text | "),
        ("abc bằng chữ", "text | "),
        ("1/0 bằng chữ", "text | "),
        ("abc = xyz bằng chữ", "text | "),
        ("Tên: abc bằng chữ", "text | "),
        ("5 + bằng chữ", "text | "),
        ("(5 bằng chữ", "text | "),
        ("5 đồng bằng chữ", "text | "),
        ("1 triệu đồng bằng chữ", "text | "),
        ("vay 500tr bằng chữ", "text | "),
        ("gửi mẹ 2tr bằng chữ", "text | "),
        ("3 bằng chữ bằng chữ", "text | "),
        ("5 bằng chu", "text | "),
        ("5 bang chữ", "text | "),
        ("5 chữ bằng", "text | "),
        ("#an bằng chữ", "text | comment@0+12"),
        ("#an total bằng", "text | comment@0+14"),
        ("#an total bằng chữ in", "text | comment@0+21"),
        ("total bằng", "text | "),
        ("total bằng thẻ", "text | "),
        ("total bang", "text | "),
        ("prev bằng", "text | "),
        ("line1 bằng", "text | "),
        ("1 tỷ 2 bằng", "text | "),
        ("1tr2 bằng", "text | "),
        ("2 triệu rưỡi bằng", "text | "),
        ("5 USD bằng", "text | "),
        ("$FPT bằng", "text | "),
        ("2 chỉ vàng bằng", "text | "),
        ("1 lượng vàng bằng chữ V", "text | "),
        ("5 KWD bằng", "text | "),
        ("x = 5 bằng", "error: Unknown unit bằng | identifier@0+1 operator@2+1 number@4+1 unit@6+4"),
        ("x = bằng chữ", "text | "),
        ("a b bằng chữ", "text | "),
        ("1250000 b", "1.250.000 b | number@0+7 unit@8+1"),
        ("1250000 bằn", "error: Unknown unit bằn | number@0+7 unit@8+3"),
        ("1250000 bằng ch", "text | "),
        ("1250000 bang c", "text | "),
        ("total b", "text | "),
        ("total bằng c", "text | "),
        ("total bang ch", "text | "),
        ("1tr2 b", "text | "),
        ("1tr2 bằng c", "text | "),
        ("#an total bằng c", "text | comment@0+16"),
        ("#an total bằng ch", "text | comment@0+17"),
        ("x = 1tr2 b", "text | "),
        ("x = 1tr2 bằng ch", "text | "),
        ("Tổng cộng: 1250000 b", "1.250.000 b | comment@0+4 comment@5+4 comment@9+1 number@11+7 unit@19+1"),
        ("Tổng cộng: 1250000 bằng ch", "text | "),
        ("1250000 bằng chữ i", "text | "),
        ("1250000 bằng chữ in", "text | "),
    ]
}

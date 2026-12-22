import Foundation
import XCTest
@testable import TallyEngine

/// Ordinary note lines that use the words of lunar phrases, and the phrases half typed. They must read exactly
/// as they did before lunar dates existed: same result, same highlighting, as recorded in `LunarRegressionMain`.
final class LunarRegressionTests: XCTestCase {
    static let lines: [String] = [
        "Tiền Tết: 5tr",
        "Quà Tết 500K #an",
        "Tết này về quê",
        "100 USD sang VND",
        "Âm lượng 50",
        "15/7",
        "15/7/2027",
        "15/6 + 1",
        "21/12/2026",
        "1/1",
        "15/7 #an",
        "15/7 âm",
        "15/7 âm lịch",
        "15/7/2027 âm",
        "15/7 dương lịch",
        "15/7 am",
        "15/7 am lich",
        "15 am lich",
        "15 am",
        "8 am",
        "am lich",
        "âm lịch",
        "âm",
        "am",
        "dương",
        "duong",
        "am = 5",
        "âm = 5",
        "Tết",
        "Tet",
        "tết",
        "TẾT",
        "Tết?",
        "Tết 2027",
        "Tet 2027",
        "Tết 2027 #an",
        "Tết 2027:",
        "# Tết 2027",
        "Tết 2027: 5tr",
        "Tết: 5tr",
        "Tết: 2027",
        "Lịch: Tết 2027",
        "Kế hoạch: Tết",
        "- Tết",
        "- Tết 2027",
        "Tết 2027 - 5tr",
        "Tết 2027 + 500K",
        "Tết 2027 x 2",
        "Tet 2027 - 5tr",
        "Tết 2027 - 10 ngày",
        "Tết 27",
        "Tết 20",
        "Tết - 5tr",
        "Tết 500K",
        "Tet 500K",
        "Tet + 5",
        "Tết âm lịch",
        "Tết Âm lịch 2027",
        "Tet am lich",
        "Tết dương lịch",
        "Tết Nguyên Đán",
        "Tết Nguyên Đán 2027",
        "Tết Dương lịch: 2tr",
        "Lì xì Tết 2tr #an",
        "Tết 5tr #an",
        "Tết 2027 5tr #an",
        "Mua đồ Tết 2027 5tr #an",
        "Tết 2027 về quê",
        "Tết 2027 = 5tr",
        "Tết sang năm",
        "Tết sang nhà ngoại",
        "sau Tết 5 days",
        "tháng 7",
        "Tháng 7: 5tr",
        "tháng 7 âm lịch",
        "tháng 7 âm 5tr #an",
        "ngày 15",
        "ngày 15/7",
        "ngày mai",
        "ngay mai",
        "Ngày mai: 5tr",
        "ngày mai 5tr #an",
        "hôm nay",
        "hom nay",
        "Hôm nay: 200K",
        "hôm nay 200K #an",
        "giá vàng hôm nay",
        "Hôm nay âm u",
        "hôm qua",
        "rằm tháng 7",
        "Rằm: 500K",
        "rằm tháng Giêng 200K #an",
        "cúng rằm 15/7 500K #an",
        "sang",
        "sang năm",
        "sang tên xe 2tr",
        "50tr sang năm",
        "2 USD sang VND",
        "today sang âm phủ",
        "1 lượng SJC sang USD",
        "today sang năm",
        "15/7 sang dương",
        "15/7 sang âm",
        "số âm",
        "-5 âm",
        "5 âm lịch",
        "5tr âm lịch",
        "3 kg âm lịch",
        "5 USD sang âm lịch",
        "Giỗ ông 15/7 âm #an",
        "Giỗ ông 15/7 âm 2tr #an",
        "Giỗ: 15/7 âm",
        "Giỗ: 15/7 âm lịch",
        "Giỗ ông 15/7 âm sang dương",
        "giỗ âm lịch",
        "lịch âm hôm nay",
        "hôm nay âm lịch nhé",
        "xem hôm nay âm lịch",
        "15/7 âm sang dương nhé",
        "3/15/7 âm sang dương",
        "15/7/27 âm sang dương",
        "1.5/7 âm sang dương",
        "15 / 7 âm sang dương",
        "115/7 âm sang dương",
        "còn bao nhiêu ngày",
        "còn bao nhiêu ngày nữa",
        "còn bao nhiêu tiền",
        "Còn 5 ngày đến Tết",
        "con 5 ngay den tet",
        "còn bao nhiêu ngày đến",
        "còn bao nhiêu ngày đến hè",
        "còn bao nhiêu ngày đến 5",
        "còn bao nhiêu ngày đến 1/1",
        "bao nhiêu ngày",
        "mấy ngày nữa đi chơi",
        "may ngay nua di choi",
        "mấy ngày Tết",
        "mấy ngày Tết 5tr #an",
        "còn bao nhiêu ngày đến Tết nhỉ",
        "còn bao nhiêu ngày đến Tết dương lịch",
        "Còn: 5tr",
        "con 5tr",
        "còn bao nhiêu ngày đến Tết = 5",
        "today",
        "2026-12-21",
        "tomorrow - today",
        "2027-02-06 - today",
        "today + 3 weeks",
        "nhuận",
        "năm nhuận",
        "Nhuận bút: 2tr",
    ]

    /// Complete phrases; every beginning of them is checked.
    static let phrases = [
        "hôm nay âm lịch", "today sang âm lịch", "ngày mai âm lịch", "2026-12-21 âm lịch", "21/12/2026 sang âm lịch", "hom nay am lich",
        "15/7 âm sang dương", "15/7 âm lịch sang dương lịch", "15/7/2027 âm sang dương", "15/6 nhuận âm sang dương", "15/7 am sang duong",
        "Tết 2027 sang dương lịch", "Tet 2027 sang duong", "Tết 2027 - today", "x = Tết 2027", "tet = Tet 2027",
        "còn bao nhiêu ngày đến Tết?", "bao nhiêu ngày nữa đến Tết 2027?", "mấy ngày nữa đến Tết", "may ngay nua den tet 2027?",
        "con bao nhieu ngay den tet", "còn bao nhiêu ngày đến 2027-01-01", "còn bao nhiêu ngày đến 1/1/2027", "còn bao nhiêu ngày đến 15/8 âm lịch",
        "con bao nhieu ngay den 30/2/2027 am lich", "30/2/2027 âm sang dương", "Giỗ: 15/7 âm sang dương #an",
        "hôm nay âm lịch lịch", "2027-02-30 âm lịch", "30/2/2027 âm lịch", "2027-02-30 sang âm lịch", "30/2/2027 sang âm",
        "line1 âm lịch", "line9 sang âm", "prev âm lịch", "x = 2027-02-30 âm lịch",
    ]

    /// Every line, and every beginning of every phrase, as it reads in this locale.
    static var texts: [String] {
        var seen: Set<String> = []
        return (lines + phrases.flatMap { phrase in (1...phrase.count).map { String(phrase.prefix($0)) } }).filter { seen.insert($0).inserted }
    }

    /// The texts that read as a whole lunar phrase. These, and only these, read differently from `main`.
    static let lunarTexts: Set<String> = [
        "hôm nay âm lịch", "today sang âm", "today sang âm lịch", "ngày mai âm lịch", "2026-12-21 âm lịch",
        "21/12/2026 sang âm", "21/12/2026 sang âm lịch", "hom nay am lich", "15/7 âm sang dương", "15/7 âm lịch sang dương",
        "15/7 âm lịch sang dương lịch", "15/7/2027 âm sang dương", "15/6 nhuận âm sang dương", "15/7 am sang duong",
        "Tết 2027 sang dương", "Tết 2027 sang dương lịch", "Tet 2027 sang duong", "còn bao nhiêu ngày đến Tết",
        "còn bao nhiêu ngày đến Tết?", "bao nhiêu ngày nữa đến Tết", "bao nhiêu ngày nữa đến Tết 2027",
        "bao nhiêu ngày nữa đến Tết 2027?", "mấy ngày nữa đến Tết", "may ngay nua den tet", "may ngay nua den tet 2027",
        "may ngay nua den tet 2027?", "con bao nhieu ngay den tet", "còn bao nhiêu ngày đến 2027-01-01",
        "còn bao nhiêu ngày đến 1/1/2027", "còn bao nhiêu ngày đến 15/8 âm", "còn bao nhiêu ngày đến 15/8 âm lịch",
        "30/2/2027 âm sang dương", "con bao nhieu ngay den 30/2/2027 am", "con bao nhieu ngay den 30/2/2027 am lich",
        // A trailing space, as while typing on.
        "hôm nay âm lịch ", "today sang âm ", "21/12/2026 sang âm ", "15/7 âm lịch sang dương ", "Tết 2027 sang dương ",
        "bao nhiêu ngày nữa đến Tết ", "may ngay nua den tet ", "còn bao nhiêu ngày đến 15/8 âm ",
        "con bao nhieu ngay den 30/2/2027 am ",
    ]

    /// Each text reads as it did on `main`, result and highlighting, unless it is a whole lunar phrase. A phrase on a
    /// reference that is not a date, such as `line1 âm lịch` alone, reads as on `main` too.
    func testEverythingElseReadsAsOnMain() throws {
        let gold = GoldFixtures.snapshot()
        for (identifier, recorded) in [("en_US", LunarRegressionMain.english), ("vi_VN", LunarRegressionMain.vietnamese)] {
            let locale = Locale(identifier: identifier)
            for text in Self.texts {
                let expected = try XCTUnwrap(recorded[text], "\(identifier): \(text) was not recorded on main")
                let actual = try GoldRegressionTests.signatures(locale: locale, document: text, gold: gold)
                if Self.lunarTexts.contains(text) {
                    XCTAssertNotNil(TallyParser(locale: locale).parse(SourceLine.split(text)[0]).lunarDisplay, text)
                    XCTAssertNotEqual(actual, [expected], "\(identifier): \(text)")
                } else {
                    XCTAssertEqual(actual, [expected], "\(identifier): \(text)")
                }
            }
        }
    }
}

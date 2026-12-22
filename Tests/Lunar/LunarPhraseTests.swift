import Foundation
import XCTest
@testable import TallyEngine

/// Lunar phrases in notes, on a fixed clock.
final class LunarPhraseTests: XCTestCase {
    private struct Clock: EvaluationClock {
        let now: Date
    }

    static let vietnam = TimeZone(identifier: "Asia/Ho_Chi_Minh")!

    /// 10:00 in Vietnam on the day.
    static func morning(_ year: Int, _ month: Int, _ day: Int, in zone: TimeZone = vietnam) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        return calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 10))!
    }

    static func context(now: Date = morning(2026, 12, 21), zone: TimeZone = vietnam) -> EvaluationContext {
        EvaluationContext(units: TallyUnits(), exchangeRates: AcceptanceEnvironment.context(units: TallyUnits(), dates: CalendarDateEvaluator()).exchangeRates,
                          dates: CalendarDateEvaluator(), clock: Clock(now: now), timeZones: SystemTimeZoneProvider(defaultTimeZone: zone))
    }

    static func results(_ document: String, locale: String = "vi_VN", now: Date = morning(2026, 12, 21),
                        zone: TimeZone = vietnam) throws -> [LineResult] {
        try TallyEvaluator(parser: TallyParser(locale: Locale(identifier: locale))).evaluate(document, context: context(now: now, zone: zone))
    }

    /// What the results column shows for each line, with `text`, `blank` and `error: …` for lines without a value.
    static func shown(_ document: String, locale: String = "vi_VN", now: Date = morning(2026, 12, 21),
                      zone: TimeZone = vietnam) throws -> [String] {
        try results(document, locale: locale, now: now, zone: zone).map { result in
            switch result.kind {
            case .value: result.formatted(with: TallyFormatter(precision: 6), locale: Locale(identifier: locale))
            case .error(let diagnostic): "error: \(diagnostic.message)"
            case .blank: "blank"
            default: result.emptyReason.map { "empty: \($0)" } ?? "text"
            }
        }
    }

    /// The civil date of a value in its own zone, or the number of days of a duration.
    static func value(_ result: LineResult) -> String {
        switch result.kind {
        case .value(.date(let date)):
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = date.timeZone
            let parts = calendar.dateComponents([.year, .month, .day, .hour], from: date.instant)
            return String(format: "%04d-%02d-%02d", parts.year!, parts.month!, parts.day!) + (parts.hour == 0 ? "" : " \(parts.hour!)h")
        case .value(.quantity(let amount, let unit)) where unit.symbol == "d": return "\(amount) days"
        case .value(.quantity(let amount, let unit)) where unit.symbol == "s": return "\(amount / 86_400) days in seconds"
        case .value(let value): return "\(value)"
        default: return "none"
        }
    }

    static func values(_ document: String, now: Date = morning(2026, 12, 21), zone: TimeZone = vietnam) throws -> [String] {
        try results(document, now: now, zone: zone).map(value)
    }

    // MARK: Solar to lunar

    func testSolarToLunar() throws {
        let lines = [
            "hôm nay âm lịch", "today âm lịch", "today sang âm lịch", "hôm nay sang âm", "2026-12-21 âm lịch",
            "21/12/2026 âm lịch", "21/12/2026 sang âm", "hom nay am lich", "HÔM NAY ÂM LỊCH", "Hôm Nay Âm Lịch",
            "hôm nay âm lịch // ghi chú", "hôm nay âm lịch?",
        ]
        for locale in ["vi_VN", "en_US"] {
            XCTAssertEqual(try Self.shown(lines.joined(separator: "\n"), locale: locale), Array(repeating: "13/11 năm Bính Ngọ", count: lines.count), locale)
            XCTAssertEqual(try Self.values(lines.joined(separator: "\n")), Array(repeating: "2026-12-21", count: lines.count))
        }
        XCTAssertEqual(try Self.shown("ngày mai âm lịch\nngay mai sang am lich\nhôm qua âm lịch\ntomorrow âm lịch"),
                       ["14/11 năm Bính Ngọ", "14/11 năm Bính Ngọ", "12/11 năm Bính Ngọ", "14/11 năm Bính Ngọ"])
        XCTAssertEqual(try Self.shown("25/7/2025 âm lịch\n24/7/2025 âm lịch\n17/2/2026 âm lịch\n16/2/2026 sang âm lịch"),
                       ["1/6 (nhuận) năm Ất Tỵ", "30/6 năm Ất Tỵ", "1/1 năm Bính Ngọ", "29/12 năm Ất Tỵ"])
    }

    func testUnicodeForms() throws {
        let composed = "hôm nay âm lịch"
        let decomposed = composed.decomposedStringWithCanonicalMapping
        XCTAssertNotEqual(Array(composed.unicodeScalars), Array(decomposed.unicodeScalars))
        XCTAssertEqual(try Self.shown(decomposed), ["13/11 năm Bính Ngọ"])
        let question = "còn bao nhiêu ngày đến Tết".decomposedStringWithCanonicalMapping
        XCTAssertEqual(try Self.values(question), ["47 days"])
    }

    /// The text shown and the hover, in the note's number format.
    static func hover(_ line: String, locale: String = "vi_VN", now: Date = morning(2026, 12, 21)) throws -> [String] {
        let lunar = try XCTUnwrap(results(line, now: now)[0].lunar, line)
        let formatter = TallyFormatter(precision: 6), locale = Locale(identifier: locale)
        return [lunar.text(with: formatter, locale: locale), lunar.detail(with: formatter, locale: locale)]
    }

    func testHover() throws {
        XCTAssertEqual(try Self.hover("hôm nay âm lịch"), ["13/11 năm Bính Ngọ", "Dương lịch: Thứ Hai, 21/12/2026"])
        XCTAssertEqual(try Self.hover("25/7/2025 âm lịch"), ["1/6 (nhuận) năm Ất Tỵ", "Dương lịch: Thứ Sáu, 25/7/2025"])
        XCTAssertEqual(try Self.hover("15/7 âm sang dương"), ["Thứ Hai, 16/8/2027", "Âm lịch: 15/7 năm Đinh Mùi"])
        XCTAssertEqual(try Self.hover("còn bao nhiêu ngày đến Tết"), ["47 ngày", "47 ngày đến Thứ Bảy, 6/2/2027\nÂm lịch: 1/1 năm Đinh Mùi"])
        XCTAssertEqual(try Self.hover("còn mấy ngày đến Tết 2028"), ["401 ngày", "401 ngày đến Thứ Tư, 26/1/2028\nÂm lịch: 1/1 năm Mậu Thân"])
    }

    /// Large counts are grouped as the note's numbers are, in the results column and on hover.
    func testLargeCountsAreGrouped() throws {
        let line = "còn bao nhiêu ngày đến 1/1/2100"
        XCTAssertEqual(try Self.hover(line, locale: "vi_VN"), ["26.674 ngày", "26.674 ngày đến Thứ Sáu, 1/1/2100\nÂm lịch: 21/11 năm Kỷ Mùi"])
        XCTAssertEqual(try Self.hover(line, locale: "en_US")[0], "26,674 ngày")
        XCTAssertEqual(try Self.shown(line, locale: "vi_VN"), ["26.674 ngày"])
        XCTAssertEqual(try Self.shown(line, locale: "en_US"), ["26,674 ngày"])
        XCTAssertEqual(try Self.shown("còn bao nhiêu ngày đến 1/1/1990"), ["-13.503 ngày"])
    }

    /// A month whose new moon is within two minutes of midnight in Vietnam may start a day apart in other calendars,
    /// and the hover says so for the dates that depend on it.
    func testNearMidnightNote() throws {
        let note = LunarResult.nearMidnightNote
        XCTAssertEqual(try Self.hover("1/6/1967 âm sang dương"), ["Thứ Bảy, 8/7/1967", "Âm lịch: 1/6 năm Đinh Mùi\n\n" + note])
        XCTAssertEqual(try Self.hover("7/7/1967 âm lịch")[1], "Dương lịch: Thứ Sáu, 7/7/1967\n\n" + note)
        XCTAssertEqual(try Self.hover("1/10/2077 âm sang dương")[0], "Thứ Ba, 16/11/2077")
        XCTAssertEqual(try Self.hover("1/9/2085 âm sang dương")[0], "Thứ Sáu, 19/10/2085")
        XCTAssertTrue(try Self.hover("còn bao nhiêu ngày đến 1/10/2077 âm")[1].hasSuffix(note))
        XCTAssertFalse(try Self.hover("hôm nay âm lịch")[1].contains(note))
        XCTAssertFalse(try Self.hover("6/7/1967 âm lịch")[1].contains(note))
    }

    // MARK: Lunar to solar

    func testLunarToSolar() throws {
        XCTAssertEqual(try Self.values("""
            15/7 âm sang dương
            15/7 âm lịch sang dương lịch
            15/7/2027 âm sang dương
            15/7/2026 âm sang dương
            15/6 nhuận âm sang dương
            1/6/2025 nhuận âm sang dương
            15/7 am sang duong
            Tết 2027 sang dương
            Tet 2027 sang duong lich
            Tết sang dương
            x = 15/8 âm sang dương
            """), ["2027-08-16", "2027-08-16", "2027-08-16", "2026-08-27", "2036-08-06", "2025-07-25", "2027-08-16",
                   "2027-02-06", "2027-02-06", "2027-02-06", "2027-09-15"])
        // The date with its weekday, without a time, in either number format.
        for locale in ["vi_VN", "en_US"] {
            XCTAssertEqual(try Self.shown("15/7/2027 âm sang dương\n15/6 nhuận âm sang dương\nTết 2027 sang dương", locale: locale),
                           ["Thứ Hai, 16/8/2027", "Thứ Tư, 6/8/2036", "Thứ Bảy, 6/2/2027"])
        }
    }

    func testMissingLunarDates() throws {
        XCTAssertEqual(try Self.shown("""
            30/3/2027 âm sang dương
            15/6/2027 nhuận âm sang dương
            31/7 âm sang dương
            15/13 âm sang dương
            0/7 âm sang dương
            Tết 2101 sang dương
            15/12/2100 âm sang dương
            Tết 1899 sang dương
            """), ["error: No lunar date 30/3 in 2027.", "error: No lunar date 15/6 nhuận in 2027.", "error: No lunar date 31/7.",
                   "error: No lunar date 15/13.", "error: No lunar date 0/7.", "error: Date is out of range.",
                   "error: Date is out of range.", "error: Date is out of range."])
        XCTAssertEqual(try Self.shown("1/1/1899 âm lịch\n2101-01-01 âm lịch"), ["error: Date is out of range.", "error: Date is out of range."])
    }

    /// Without a year, the next time the date comes, today included.
    func testNextOccurrenceAroundTheDay() throws {
        // 15/7 năm Bính Ngọ was 2026-08-27.
        XCTAssertEqual(try Self.values("15/7 âm sang dương", now: Self.morning(2026, 8, 26)), ["2026-08-27"])
        XCTAssertEqual(try Self.values("15/7 âm sang dương", now: Self.morning(2026, 8, 27)), ["2026-08-27"])
        XCTAssertEqual(try Self.values("15/7 âm sang dương", now: Self.morning(2026, 8, 28)), ["2027-08-16"])
        // 30/3 is missing in 2027, so the next one is in 2028.
        XCTAssertEqual(try Self.values("30/3 âm sang dương"), ["2028-04-24"])
    }

    func testTurnOfTheLunarYear() throws {
        // Bính Ngọ ends with a 29-day month, so 30/12 next comes in 2033.
        let eve = Self.morning(2027, 2, 5)
        XCTAssertEqual(try Self.shown("hôm nay âm lịch\nngày mai âm lịch", now: eve), ["29/12 năm Bính Ngọ", "1/1 năm Đinh Mùi"])
        XCTAssertEqual(try Self.values("còn bao nhiêu ngày đến Tết\n1/1 âm sang dương\n30/12 âm sang dương", now: eve),
                       ["1 days", "2027-02-06", "2033-01-30"])
        let tet = Self.morning(2027, 2, 6)
        XCTAssertEqual(try Self.values("còn bao nhiêu ngày đến Tết\nTết sang dương\n30/12 âm sang dương", now: tet),
                       ["0 days", "2027-02-06", "2033-01-30"])
        XCTAssertEqual(try Self.values("còn bao nhiêu ngày đến Tết", now: Self.morning(2027, 2, 7)), ["353 days"])
        XCTAssertEqual(try Self.values("còn bao nhiêu ngày đến Tết 2027", now: Self.morning(2027, 2, 7)), ["-1 days"])
    }

    // MARK: Days to go

    func testDaysToGo() throws {
        XCTAssertEqual(try Self.values("""
            còn bao nhiêu ngày đến Tết
            còn bao nhiêu ngày đến Tết?
            bao nhiêu ngày nữa đến Tết
            mấy ngày nữa đến Tết?
            con bao nhieu ngay den tet
            MẤY NGÀY NỮA ĐẾN TẾT
            còn bao nhiêu ngày đến Tết 2028
            còn bao nhiêu ngày đến 2027-01-01
            còn bao nhiêu ngày đến 1/1/2027
            còn bao nhiêu ngày đến 15/8 âm
            còn bao nhiêu ngày đến 15/8 âm lịch?
            còn bao nhiêu ngày đến 21/12/2026
            """), ["47 days", "47 days", "47 days", "47 days", "47 days", "47 days", "401 days", "11 days", "11 days",
                   "268 days", "268 days", "0 days"])
        // A number of days, which calculates like `prev to days` after a date difference.
        XCTAssertEqual(try Self.shown("còn bao nhiêu ngày đến Tết\nprev to weeks\ncòn bao nhiêu ngày đến Tết\nprev + 1 day\nprev * 2\nprev to s",
                                      locale: "en_US"),
                       ["47 ngày", "6.71 wk", "47 ngày", "48 d", "96 d", "8,294,400 s"])
        // `prev + 1` reads as it does after `47 days`.
        XCTAssertEqual(try Self.shown("còn bao nhiêu ngày đến Tết\nprev + 1", locale: "en_US")[1],
                       try Self.shown("47 days\nprev + 1", locale: "en_US")[1])
        XCTAssertEqual(try Self.shown("còn bao nhiêu ngày đến Tết 2027", now: Self.morning(2027, 2, 7)), ["-1 ngày"])
        // Two counts add up in a total.
        XCTAssertEqual(try Self.shown("còn bao nhiêu ngày đến Tết\ncòn bao nhiêu ngày đến 1/1/2027\ntotal", locale: "en_US"),
                       ["47 ngày", "11 ngày", "58 d"])
        XCTAssertEqual(try Self.shown("còn bao nhiêu ngày đến 30/3/2027 âm"), ["error: No lunar date 30/3 in 2027."])
    }

    // MARK: Time zones

    /// The calendar is Vietnam's, and today is the day on the Mac's clock wherever it is.
    func testOtherTimeZones() throws {
        let losAngeles = TimeZone(identifier: "America/Los_Angeles")!
        // 10:00 on 21/12 in Vietnam is still 20/12 in California.
        let now = Self.morning(2026, 12, 21)
        XCTAssertEqual(try Self.shown("hôm nay âm lịch", now: now, zone: losAngeles), ["12/11 năm Bính Ngọ"])
        XCTAssertEqual(try Self.values("còn bao nhiêu ngày đến Tết\nTết 2027 sang dương", now: now, zone: losAngeles),
                       ["48 days", "2027-02-06"])
        let tokyo = TimeZone(identifier: "Asia/Tokyo")!
        XCTAssertEqual(try Self.shown("hôm nay âm lịch", now: now, zone: tokyo), ["13/11 năm Bính Ngọ"])
        // Across a change to summer time, the count is still in whole days.
        let spring = Self.morning(2027, 3, 1, in: losAngeles)
        XCTAssertEqual(try Self.values("còn bao nhiêu ngày đến 2027-04-01", now: spring, zone: losAngeles), ["31 days"])
        XCTAssertEqual(try Self.values("15/7/2027 âm sang dương", now: spring, zone: losAngeles), ["2027-08-16"])
    }

    /// Samoa skipped 30/12/2011. A lunar date that falls on it is an error, not the day after.
    func testADayMissingFromTheTimeZone() throws {
        let apia = TimeZone(identifier: "Pacific/Apia")!
        let now = Self.morning(2011, 12, 29, in: apia)
        let error = "error: 30/12/2011 is not a day in this time zone."
        XCTAssertEqual(try Self.shown("5/12/2011 âm sang dương\n6/12/2011 âm sang dương\n7/12/2011 âm sang dương", now: now, zone: apia),
                       ["Thứ Năm, 29/12/2011", error, "Thứ Bảy, 31/12/2011"])
        XCTAssertEqual(try Self.shown("còn bao nhiêu ngày đến 6/12 âm\ncòn bao nhiêu ngày đến 7/12 âm", now: now, zone: apia),
                       [error, "1 ngày"])
        XCTAssertEqual(try Self.shown("hôm nay âm lịch\nngày mai âm lịch", now: now, zone: apia), ["5/12 năm Tân Mão", "7/12 năm Tân Mão"])
    }

    /// Day counts are civil dates on the Mac's calendar: a date that lasted 47 hours counts once, a date that never
    /// was doesn't count, and Foundation's own day difference is not relied on.
    func testDayCountsAcrossChangesOfDate() throws {
        func instant(_ text: String) -> Date { ISO8601DateFormatter().date(from: text)! }
        // Kwajalein put its clocks back 23 hours on 30/9/1969, and skipped 21/8/1993.
        let kwajalein = TimeZone(identifier: "Pacific/Kwajalein")!
        let longDay = instant("1969-09-30T01:00:00Z")
        XCTAssertEqual(try Self.shown("còn bao nhiêu ngày đến 1969-10-01\ncòn bao nhiêu ngày đến 20/8/1969 âm\nngày mai âm lịch",
                                      now: longDay, zone: kwajalein), ["1 ngày", "1 ngày", "20/8 năm Kỷ Dậu"])
        XCTAssertEqual(try Self.shown("còn bao nhiêu ngày đến 1969-09-30", now: instant("1969-10-01T22:00:00Z"), zone: kwajalein), ["-1 ngày"])
        XCTAssertEqual(try Self.values("còn bao nhiêu ngày đến 1993-08-22", now: longDay, zone: kwajalein), ["8726 days"])
        XCTAssertEqual(try Self.values("còn bao nhiêu ngày đến 1969-09-30", now: instant("1993-08-22T01:00:00Z"), zone: kwajalein), ["-8726 days"])
        XCTAssertEqual(try Self.shown("còn bao nhiêu ngày đến 1993-08-21", now: longDay, zone: kwajalein),
                       ["error: 21/8/1993 is not a day in this time zone."])
        // Samoa skipped 30/12/2011.
        let apia = TimeZone(identifier: "Pacific/Apia")!
        XCTAssertEqual(try Self.values("còn bao nhiêu ngày đến 2011-12-31\ncòn bao nhiêu ngày đến 2012-01-02",
                                       now: Self.morning(2011, 12, 29, in: apia), zone: apia), ["1 days", "3 days"])
        XCTAssertEqual(try Self.values("còn bao nhiêu ngày đến 2011-12-29\ncòn bao nhiêu ngày đến 2011-12-28",
                                       now: Self.morning(2011, 12, 31, in: apia), zone: apia), ["-1 days", "-2 days"])
        // An ordinary change to summer time.
        let losAngeles = TimeZone(identifier: "America/Los_Angeles")!
        XCTAssertEqual(try Self.values("còn bao nhiêu ngày đến 2027-03-15", now: Self.morning(2027, 3, 13, in: losAngeles), zone: losAngeles),
                       ["2 days"])
        XCTAssertEqual(try Self.values("còn bao nhiêu ngày đến 2027-03-13", now: Self.morning(2027, 3, 15, in: losAngeles), zone: losAngeles),
                       ["-2 days"])
    }

    /// A date typed that the Mac's time zone skipped says so, as a lunar date on it does.
    func testASkippedSolarDate() throws {
        let apia = TimeZone(identifier: "Pacific/Apia")!
        let error = "error: 30/12/2011 is not a day in this time zone."
        XCTAssertEqual(try Self.shown("2011-12-30\ncòn bao nhiêu ngày đến 2011-12-30\ncòn bao nhiêu ngày đến 30/12/2011",
                                      now: Self.morning(2011, 12, 29, in: apia), zone: apia), [error, error, error])
        XCTAssertEqual(try Self.shown("2027-02-30"), ["error: Invalid date 2027-02-30. Use YYYY-MM-DD."])
    }

    // MARK: Calculations

    func testWorksInCalculations() throws {
        XCTAssertEqual(try Self.values("""
            hôm nay âm lịch
            prev + 3 days
            Tết 2027 sang dương
            line3 - today
            tet = Tết 2028 sang dương
            tet - 1 day
            ngay = 21/12/2026 âm lịch
            còn bao nhiêu ngày đến Tết
            prev * 2
            """), ["2026-12-21", "2026-12-24", "2027-02-06", "47 days in seconds", "2028-01-26", "2028-01-25", "2026-12-21", "47 days", "94 days"])
        // A variable or `prev` that holds a date.
        let date = try Self.shown("2027-02-06")[0]
        XCTAssertEqual(try Self.shown("a = 2027-02-06\na âm lịch\na sang âm\nTết 2027 sang dương\nprev âm lịch\nline4 âm lịch"),
                       [date, "1/1 năm Đinh Mùi", "1/1 năm Đinh Mùi", "Thứ Bảy, 6/2/2027",
                        "1/1 năm Đinh Mùi", "1/1 năm Đinh Mùi"])
        // Anything else stays note text, as on `main`.
        XCTAssertEqual(try Self.shown("x âm lịch\nb = 5\nb âm lịch\nprev âm lịch\n5 USD\nprev âm lịch"),
                       ["text", "5", "text", "text", "5 USD", "text"])
        // A reference that never gives a date is plain text, with nothing colored, as on `main`.
        for line in ["line9 âm lịch", "line1 âm lịch", "line9 sang âm", "prev âm lịch"] {
            let result = try Self.results(line)[0]
            XCTAssertEqual(try Self.shown(line), ["text"], line)
            XCTAssertTrue(result.references.isEmpty, line)
            XCTAssertFalse(result.tokens.contains { $0.kind == .reference || $0.kind == .keyword }, line)
        }
        // A reference to text is text too.
        XCTAssertEqual(try Self.shown("Tết này về quê\nline1 âm lịch"), ["text", "text"])
        XCTAssertTrue(try Self.results("Tết này về quê\nline1 âm lịch")[1].references.isEmpty)
    }

    /// A date outside 1900–2100 is out of range however it reaches the phrase, as when it is typed.
    func testDatesOutOfRangeThroughReferences() throws {
        let error = "error: Date is out of range."
        XCTAssertEqual(try Self.shown("a = 2101-01-01\na âm lịch\na sang âm"), [try Self.shown("2101-01-01")[0], error, error])
        XCTAssertEqual(try Self.shown("1899-12-31\nprev âm lịch"), [try Self.shown("1899-12-31")[0], error])
        XCTAssertEqual(try Self.shown("2101-01-01\nline1 âm lịch\nline1 sang âm lịch"), [try Self.shown("2101-01-01")[0], error, error])
        XCTAssertEqual(try Self.shown("2101-01-01 âm lịch"), [error])
    }

    // MARK: The day changes

    /// Each evaluation reads the clock, so the next one after midnight shows the new day.
    func testTheNextEvaluationShowsTheNewDay() throws {
        let note = "hôm nay âm lịch\ncòn bao nhiêu ngày đến Tết\n15/7 âm sang dương"
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = Self.vietnam
        let beforeMidnight = calendar.date(from: DateComponents(year: 2026, month: 8, day: 27, hour: 23, minute: 59))!
        XCTAssertEqual(try Self.shown(note, now: beforeMidnight)[0], "15/7 năm Bính Ngọ")
        XCTAssertEqual(try Self.values(note, now: beforeMidnight).dropFirst(), ["163 days", "2026-08-27"])
        let afterMidnight = beforeMidnight.addingTimeInterval(120)
        XCTAssertEqual(try Self.shown(note, now: afterMidnight)[0], "16/7 năm Bính Ngọ")
        XCTAssertEqual(try Self.values(note, now: afterMidnight).dropFirst(), ["162 days", "2027-08-16"])
    }

    // MARK: Copy and export

    func testFormattedTextIsWhatCopyAndExportUse() throws {
        let results = try Self.results("hôm nay âm lịch\nTết 2027 sang dương\nhôm nay")
        let formatter = TallyFormatter(precision: 6)
        let locale = Locale(identifier: "vi_VN")
        XCTAssertEqual(results[0].formatted(with: formatter, locale: locale), "13/11 năm Bính Ngọ")
        XCTAssertEqual(results[0].formattedParts(with: formatter, locale: locale), ["13/11 năm Bính Ngọ"])
        XCTAssertEqual(results[1].formatted(with: formatter, locale: locale), "Thứ Bảy, 6/2/2027")
        XCTAssertNil(results[2].lunar)
    }

    func testHighlighting() throws {
        let tokens = try Self.results("15/6 nhuận âm sang dương lịch")[0].tokens.map { "\($0.kind)@\($0.range.location)" }
        XCTAssertEqual(tokens, ["date@0", "date@2", "date@3", "keyword@5", "keyword@11", "keyword@14", "keyword@19", "keyword@25"])
    }
}

private extension LineResult {
    var value: Value? {
        if case .value(let value) = kind { return value }
        return nil
    }
}

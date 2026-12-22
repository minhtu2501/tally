import Foundation
import XCTest
@testable import TallyEngine

/// The calendar itself, against sources that are not Tally's own: JPL's DE440 ephemeris, the Vietnamese Wikipedia,
/// and the calendars in Foundation.
final class LunarCalendarTests: XCTestCase {
    private typealias Calendar = TallyEngine.LunarCalendar

    private static func day(_ year: Int, _ month: Int, _ day: Int) -> Int {
        var gregorian = Foundation.Calendar(identifier: .gregorian)
        gregorian.timeZone = .gmt
        let date = gregorian.date(from: DateComponents(year: year, month: month, day: day))!
        return Int(date.timeIntervalSinceReferenceDate / 86_400)
    }

    private static func iso(_ day: Int) -> String {
        let date = Calendar.civil(day)
        return String(format: "%04d-%02d-%02d", date.year, date.month, date.day)
    }

    private var monthsInRange: [Calendar.Month] {
        Calendar.months.filter { Calendar.years.contains(Calendar.civil($0.start).year) }
    }

    func testEveryDayConvertsToLunarAndBack() throws {
        let first = Self.day(1900, 1, 1), last = Self.day(2100, 12, 31)
        for day in first...last {
            let lunar = try XCTUnwrap(Calendar.lunarDate(ofDay: day), Self.iso(day))
            let back = try Calendar.day(ofLunar: lunar.day, month: lunar.month, isLeap: lunar.isLeap, year: lunar.year, from: first)
            if back != day { XCTFail("\(Self.iso(day)) → \(lunar.text) → \(Self.iso(back))"); return }
        }
        XCTAssertNil(Calendar.lunarDate(ofDay: first - 1))
        XCTAssertNil(Calendar.lunarDate(ofDay: last + 1))
    }

    func testMonthsAndYearsFollowTheRules() {
        let months = Calendar.months
        for (month, next) in zip(months, months.dropLast().dropFirst().isEmpty ? [] : Array(months.dropFirst())) {
            XCTAssertTrue([29, 30].contains(month.length), Self.iso(month.start))
            XCTAssertEqual(month.start + month.length, next.start)
            if next.isLeap {
                // A leap month repeats the number of the month before it, in the same year.
                XCTAssertEqual(next.number, month.number, Self.iso(next.start))
                XCTAssertEqual(next.year, month.year)
            } else {
                XCTAssertEqual(next.number, month.number % 12 + 1, Self.iso(next.start))
                XCTAssertEqual(next.year, month.year + (month.number == 12 ? 1 : 0))
            }
        }
        let years = Dictionary(grouping: months, by: \.year).filter { (1900...2100).contains($0.key) }
        XCTAssertEqual(years.count, 201)
        for (year, months) in years {
            let leaps = months.filter(\.isLeap).count
            XCTAssertEqual(months.count, 12 + leaps, "\(year)")
            XCTAssertLessThanOrEqual(leaps, 1, "\(year)")
        }
    }

    /// The 11th month holds the December solstice: the day in Vietnam of the instant from DE440 is one of its days.
    func testTheEleventhMonthHoldsTheSolstice() {
        XCTAssertEqual(LunarSolstices.december.count, 203)
        for solstice in LunarSolstices.december {
            let day = Int((solstice + 7.0 / 24).rounded(.down))
            let year = Calendar.civil(day).year
            let eleventh = Calendar.months.filter { $0.number == 11 && !$0.isLeap && $0.year == year }
            XCTAssertEqual(eleventh.count, 1, "\(year)")
            guard let month = eleventh.first else { continue }
            XCTAssertTrue((month.start..<month.start + month.length).contains(day), "\(Self.iso(day)) not in \(Self.iso(month.start))")
        }
    }

    /// The table, from DE440, against Meeus's formulas, which share none of its code or data. They differ only on the
    /// months whose new moon is within seconds of midnight in Vietnam, which the table marks.
    func testMonthsMatchMeeus() {
        let table = monthsInRange
        let meeus = Dictionary(uniqueKeysWithValues: MeeusMonths.months.map { ($0.start, $0) })
        var differences: [String] = []
        for month in table {
            guard let other = meeus[month.start] ?? meeus[month.start - 1] ?? meeus[month.start + 1],
                  other.number == month.number, other.isLeap == month.isLeap else {
                differences.append("\(Self.iso(month.start)) missing")
                continue
            }
            if other.start != month.start {
                differences.append("\(Self.iso(month.start)) ≠ \(Self.iso(other.start))")
                XCTAssertTrue(month.isNearMidnight, Self.iso(month.start))
            }
        }
        XCTAssertEqual(differences, ["1967-07-08 ≠ 1967-07-07", "2077-11-16 ≠ 2077-11-15", "2085-10-19 ≠ 2085-10-18"])
        XCTAssertEqual(table.filter(\.isLeap).count, 74)
    }

    /// The months whose new moon falls within two minutes of midnight in Vietnam, where calendars may differ by a day.
    func testNearMidnightMonths() throws {
        XCTAssertEqual(Calendar.months.filter(\.isNearMidnight).map { Self.iso($0.start) },
                       ["1944-06-20", "1967-07-08", "1998-09-21", "2054-05-08", "2072-12-09", "2077-11-16", "2085-10-19"])
        XCTAssertEqual(Self.iso(try Calendar.day(ofLunar: 1, month: 6, isLeap: false, year: 1967, from: 0)), "1967-07-08")
        XCTAssertEqual(Self.iso(try Calendar.day(ofLunar: 1, month: 10, isLeap: false, year: 2077, from: 0)), "2077-11-16")
        XCTAssertEqual(Self.iso(try Calendar.day(ofLunar: 1, month: 9, isLeap: false, year: 2085, from: 0)), "2085-10-19")
        XCTAssertEqual(Self.iso(try Calendar.day(ofLunar: 1, month: 4, isLeap: false, year: 2054, from: 0)), "2054-05-08")
        // The month's days, and the day before it, which would be its first if the month started a day early.
        XCTAssertTrue(Calendar.isNearMidnight(day: Self.day(1967, 7, 7)))
        XCTAssertTrue(Calendar.isNearMidnight(day: Self.day(1967, 8, 5)))
        XCTAssertFalse(Calendar.isNearMidnight(day: Self.day(1967, 7, 6)))
        XCTAssertFalse(Calendar.isNearMidnight(day: Self.day(2026, 12, 21)))
    }

    func testTetMatchesWikipedia() throws {
        XCTAssertEqual(LunarReferenceData.wikipediaTet.count, 108)
        for tet in LunarReferenceData.wikipediaTet {
            let day = try Calendar.day(ofLunar: 1, month: 1, isLeap: false, year: tet.year, from: 0)
            XCTAssertEqual(Self.iso(day), String(format: "%04d-%02d-%02d", tet.year, tet.month, tet.day))
        }
    }

    /// Foundation's Chinese calendar works in UTC+8, so Tết and the Chinese New Year fall on different days in these
    /// years, and 1985's is a month apart.
    func testTetDiffersFromTheChineseNewYearInTheKnownYears() throws {
        var chinese = Foundation.Calendar(identifier: .chinese)
        chinese.timeZone = TimeZone(secondsFromGMT: 8 * 3_600)!
        var differing: [Int] = []
        for year in 1900...2100 {
            let tet = try Calendar.day(ofLunar: 1, month: 1, isLeap: false, year: year, from: 0)
            let noon = Date(timeIntervalSinceReferenceDate: Double(tet) * 86_400 + 43_200)
            let parts = chinese.dateComponents([.month, .day], from: noon)
            if parts.month != 1 || parts.day != 1 || parts.isLeapMonth == true { differing.append(year) }
        }
        XCTAssertEqual(differing, [1903, 1916, 1935, 1965, 1968, 1969, 1985, 2007, 2030, 2053])
        XCTAssertEqual(Self.iso(try Calendar.day(ofLunar: 1, month: 1, isLeap: false, year: 2007, from: 0)), "2007-02-17")
        XCTAssertEqual(Self.iso(try Calendar.day(ofLunar: 1, month: 1, isLeap: false, year: 2030, from: 0)), "2030-02-02")
        XCTAssertEqual(Self.iso(try Calendar.day(ofLunar: 1, month: 1, isLeap: false, year: 1985, from: 0)), "1985-01-21")
    }

    /// macOS 26 has a Vietnamese calendar of its own. From 1968, when Vietnam took UTC+7, it agrees except where it
    /// follows China in 1984–85 (Wikipedia, and the official calendar, put Tết on 21/1/1985).
    func testMonthsMatchFoundationsVietnameseCalendar() throws {
        guard let system = NSCalendar(calendarIdentifier: NSCalendar.Identifier("vietnamese")) else {
            throw XCTSkip("This macOS has no Vietnamese calendar.")
        }
        system.timeZone = TimeZone(secondsFromGMT: 7 * 3_600)!
        var differences: [String] = []
        for month in monthsInRange where Calendar.civil(month.start).year >= 1968 {
            let noon = Date(timeIntervalSinceReferenceDate: Double(month.start) * 86_400 + 18_000)
            let parts = system.components([.month, .day], from: noon)
            if parts.day != 1 || parts.month != month.number || parts.isLeapMonth != month.isLeap {
                differences.append(Self.iso(month.start))
            }
        }
        XCTAssertEqual(differences, ["1984-12-22", "1985-01-21", "1985-02-20", "1985-03-21"])
    }

    func testYearNamesAndText() throws {
        XCTAssertEqual(LunarDate(day: 13, month: 11, year: 2026, isLeap: false).text, "13/11 năm Bính Ngọ")
        XCTAssertEqual(LunarDate(day: 1, month: 6, year: 2025, isLeap: true).text, "1/6 (nhuận) năm Ất Tỵ")
        XCTAssertEqual(LunarDate(day: 1, month: 1, year: 1900, isLeap: false).yearName, "Canh Tý")
        XCTAssertEqual(LunarDate(day: 1, month: 1, year: 2027, isLeap: false).yearName, "Đinh Mùi")
        XCTAssertEqual(LunarDate(day: 1, month: 1, year: 2100, isLeap: false).yearName, "Canh Thân")
        XCTAssertEqual(Calendar.lunarDate(ofDay: Self.day(2026, 12, 21))?.text, "13/11 năm Bính Ngọ")
        XCTAssertEqual(Calendar.lunarDate(ofDay: Self.day(2025, 7, 25))?.text, "1/6 (nhuận) năm Ất Tỵ")
        // The first days of 1900 are still in the lunar year that started in 1899.
        XCTAssertEqual(Calendar.lunarDate(ofDay: Self.day(1900, 1, 1))?.text, "1/12 năm Kỷ Hợi")
    }

    func testMissingDates() {
        let today = Self.day(2026, 12, 21)
        func message(_ day: Int, _ month: Int, leap: Bool = false, _ year: Int?) -> String? {
            do {
                _ = try Calendar.day(ofLunar: day, month: month, isLeap: leap, year: year, from: today)
                return nil
            } catch {
                return (error as? Diagnostic)?.message
            }
        }
        XCTAssertEqual(message(30, 3, 2027), "No lunar date 30/3 in 2027.")
        XCTAssertEqual(message(15, 6, leap: true, 2027), "No lunar date 15/6 nhuận in 2027.")
        XCTAssertEqual(message(31, 1, nil), "No lunar date 31/1.")
        XCTAssertEqual(message(1, 13, nil), "No lunar date 1/13.")
        XCTAssertEqual(message(1, 1, 2101), "Date is out of range.")
        XCTAssertEqual(message(15, 12, 2100), "Date is out of range.")
        XCTAssertNil(message(15, 11, 2100))
    }

    func testMonthsAreQuickToWorkOut() {
        measure { _ = Calendar.lunarDate(ofDay: Self.day(2050, 1, 1)) }
    }
}

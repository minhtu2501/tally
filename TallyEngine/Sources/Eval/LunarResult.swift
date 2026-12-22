import Foundation

/// What a line with a lunar phrase shows in place of its value: `13/11 năm Bính Ngọ` or `Thứ Hai, 16/8/2027` for a
/// date, `47 ngày` for a number of days. The hover gives the other calendar.
public struct LunarResult: Equatable, Sendable {
    public let display: LunarDisplay
    /// The solar date with its weekday, `Thứ Hai, 21/12/2026`.
    public let solar: String
    /// The lunar date, `13/11 năm Bính Ngọ`.
    public let lunar: String
    /// Whole days from today to the date, for a number of days.
    public let days: Int
    /// Whether the date falls in a month whose new moon is so close to midnight in Vietnam that calendars made
    /// with other ephemerides may start the month a day apart.
    public let isNearMidnight: Bool

    static let nearMidnightNote = "Ngày này có thể lệch một ngày giữa các lịch: trăng mới của tháng rơi sát nửa đêm giờ Việt Nam."

    /// Shown in place of the formatted value. A number of days is in the note's number format: `1.000 ngày`.
    public func text(with formatter: any ValueFormatting, locale: Locale) -> String {
        switch display {
        case .lunarDate: lunar
        case .solarDate: solar
        case .dayCount: Self.days(days, with: formatter, locale: locale)
        }
    }

    /// The hover: the other calendar, and a note when the month's new moon is near midnight.
    public func detail(with formatter: any ValueFormatting, locale: Locale) -> String {
        let detail = switch display {
        case .lunarDate: "Dương lịch: \(solar)"
        case .solarDate: "Âm lịch: \(lunar)"
        case .dayCount: "\(Self.days(days, with: formatter, locale: locale)) đến \(solar)\nÂm lịch: \(lunar)"
        }
        return isNearMidnight ? detail + "\n\n" + Self.nearMidnightNote : detail
    }

    private static func days(_ days: Int, with formatter: any ValueFormatting, locale: Locale) -> String {
        formatter.format(.number(Decimal(days)), locale: locale) + " ngày"
    }

    private static let weekdays = ["Thứ Hai", "Thứ Ba", "Thứ Tư", "Thứ Năm", "Thứ Sáu", "Thứ Bảy", "Chủ Nhật"]

    /// `Thứ Hai, 21/12/2026`.
    static func solarText(ofDay day: Int) -> String {
        let date = LunarCalendar.civil(day)
        // 2001-01-01, day 0, was a Monday.
        return "\(weekdays[(day % 7 + 7) % 7]), \(date.day)/\(date.month)/\(date.year)"
    }

    /// The line's value and what it shows. `value` is the date the phrase names.
    static func make(_ display: LunarDisplay, of value: Value, now: Date, context: EvaluationContext) throws -> (Value, LunarResult) {
        guard case .date(let date) = value else { throw Diagnostic(message: "Expected a date") }
        let day = LunarCalendar.dayNumber(of: date)
        guard let lunar = LunarCalendar.lunarDate(ofDay: day) else { throw Diagnostic(message: "Date is out of range.") }
        var days = 0
        var shown = value
        if display == .dayCount {
            guard let unit = context.units.unit(for: "d") else { throw Diagnostic(message: "Days are unavailable") }
            // Dates on the Mac's calendar, from today's: a date that lasted 47 hours counts once, a date the time
            // zone skipped not at all, and one that is the target is an error.
            let zone = context.timeZones.defaultTimeZone
            _ = try LunarCalendar.date(ofDay: day, in: zone)
            let today = LunarCalendar.dayNumber(of: ZonedDate(instant: now, timeZone: zone))
            days = LunarCalendar.civilDays(from: today, to: day, in: zone)
            shown = .quantity(Decimal(days), unit: unit)
        }
        let result = LunarResult(display: display, solar: solarText(ofDay: day), lunar: lunar.text, days: days,
                                 isNearMidnight: LunarCalendar.isNearMidnight(day: day))
        return (shown, result)
    }
}

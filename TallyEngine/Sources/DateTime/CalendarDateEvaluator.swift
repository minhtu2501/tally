import Foundation

public struct SystemEvaluationClock: EvaluationClock {
    public init() {}

    public var now: Date { Date() }
}

public struct SystemTimeZoneProvider: TimeZoneProviding {
    public let defaultTimeZone: TimeZone

    public init(defaultTimeZone: TimeZone = .current) {
        self.defaultTimeZone = defaultTimeZone
    }

    public func timeZone(for identifier: String) -> TimeZone? {
        let name = identifier.trimmingCharacters(in: .whitespacesAndNewlines)
        switch name.lowercased() {
        case "tokyo", "jst": return TimeZone(identifier: "Asia/Tokyo")
        case "pst": return TimeZone(secondsFromGMT: -8 * 3_600)
        case "ict": return TimeZone(secondsFromGMT: 7 * 3_600)
        case "utc", "gmt": return .gmt
        default: return TimeZone(identifier: name)
        }
    }
}

public struct CalendarDateEvaluator: DateEvaluating {
    public init() {}

    public func resolve(
        _ expression: DateExpression,
        now: Date,
        timeZones: any TimeZoneProviding
    ) throws -> ZonedDate {
        let zone = timeZones.defaultTimeZone
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone

        switch expression {
        case .now:
            return ZonedDate(instant: now, timeZone: zone)
        case .today:
            return ZonedDate(instant: calendar.startOfDay(for: now), timeZone: zone)
        case .yesterday, .tomorrow:
            let offset = expression == .yesterday ? -1 : 1
            guard let day = calendar.date(byAdding: .day, value: offset, to: now) else {
                throw Diagnostic(message: "Date is out of range.")
            }
            return ZonedDate(instant: calendar.startOfDay(for: day), timeZone: zone)
        case let .literal(text, identifier):
            if let identifier {
                guard let explicitZone = timeZones.timeZone(for: identifier) else {
                    throw Diagnostic(message: "Unknown time zone \(identifier).")
                }
                calendar.timeZone = explicitZone
            }
            guard let day = GregorianDay.parse(text, calendar: calendar) else {
                var utc = Calendar(identifier: .gregorian)
                utc.timeZone = .gmt
                // A real date that this time zone skipped, as 2011-12-30 in Samoa.
                if let skipped = GregorianDay.parse(text, calendar: utc) {
                    let parts = utc.dateComponents([.year, .month, .day], from: skipped)
                    throw Diagnostic(message: "\(parts.day!)/\(parts.month!)/\(parts.year!) is not a day in this time zone.")
                }
                throw Diagnostic(message: "Invalid date \(text). Use YYYY-MM-DD.")
            }
            return ZonedDate(instant: day, timeZone: calendar.timeZone)
        case let .lunar(day, month, year, isLeap):
            let today = LunarCalendar.dayNumber(of: ZonedDate(instant: now, timeZone: zone))
            let found = try LunarCalendar.day(ofLunar: day, month: month, isLeap: isLeap, year: year, from: today)
            return try LunarCalendar.date(ofDay: found, in: zone)
        case let .tet(year):
            return try resolve(.lunar(day: 1, month: 1, year: year, isLeap: false), now: now, timeZones: timeZones)
        }
    }

    public func adding(
        _ amount: Decimal,
        unit: Unit,
        to date: ZonedDate,
        units: any UnitProviding
    ) throws -> ZonedDate {
        guard unit.dimension == .time else {
            throw Diagnostic(message: "Adding to a date requires a time unit.")
        }
        guard amount.isFinite else {
            throw Diagnostic(message: "Date offset is out of range.")
        }

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = date.timeZone

        let instant: Date
        if let component = calendarComponent(for: unit), let count = Int(amount.description) {
            // Bound the input before calling Calendar, which can overflow on extreme offsets.
            let maximumDays = GregorianDay.years.count * 366
            let limit = component == .weekOfYear ? maximumDays / 7 : maximumDays
            guard (-limit...limit).contains(count),
                  let shifted = calendar.date(byAdding: component, value: count, to: date.instant) else {
                throw Diagnostic(message: "Date offset is out of range.")
            }
            instant = shifted
        } else {
            guard let seconds = units.unit(for: "s") else {
                throw Diagnostic(message: "The seconds unit is unavailable.")
            }
            let duration = unit == seconds ? amount : try units.convert(amount, from: unit, to: seconds)
            let interval = NSDecimalNumber(decimal: duration).doubleValue
            guard interval.isFinite else {
                throw Diagnostic(message: "Date offset is out of range.")
            }
            instant = date.instant.addingTimeInterval(interval)
        }
        let civilYear = calendar.dateComponents([.era, .year], from: instant)
        guard civilYear.era == 1, let year = civilYear.year, GregorianDay.years.contains(year) else {
            throw Diagnostic(message: "Date offset is out of range.")
        }
        return ZonedDate(instant: instant, timeZone: date.timeZone)
    }

    public func seconds(from start: ZonedDate, to end: ZonedDate) -> Decimal {
        Decimal(end.instant.timeIntervalSince(start.instant))
    }

    private func calendarComponent(for unit: Unit) -> Calendar.Component? {
        switch unit.symbol.lowercased() {
        case "d", "day", "days": return .day
        case "w", "wk", "wks", "week", "weeks": return .weekOfYear
        default: return nil
        }
    }
}

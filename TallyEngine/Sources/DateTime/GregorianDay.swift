import Foundation

enum GregorianDay {
    static let years = 1...9_999

    static func parse(_ text: String, calendar: Calendar) -> Date? {
        let parts = text.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.map(\.utf8.count) == [4, 2, 2],
              parts.allSatisfy({ $0.utf8.allSatisfy { (48...57).contains($0) } }),
              let year = Int(parts[0]), years.contains(year),
              let month = Int(parts[1]), let day = Int(parts[2]) else {
            return nil
        }

        let requested = DateComponents(year: year, month: month, day: day)
        guard let date = calendar.date(from: requested),
              calendar.dateComponents([.year, .month, .day], from: date) == requested else {
            return nil
        }
        return calendar.startOfDay(for: date)
    }
}

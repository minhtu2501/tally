import SwiftUI
import TallyEngine

extension StockPriceStatus {
    var credit: String { "\(sources.map(\.name).joined(separator: " and ")), may be delayed" }

    var title: String {
        guard let updated else { return "No stock prices yet" }
        return "\(isStale ? "Stale stock prices" : "Stock prices") · \(updated.formatted(date: .abbreviated, time: .shortened))"
    }

    var detail: String {
        missing.isEmpty ? "Stock price status" : "No price for \(missing.joined(separator: ", "))"
    }
}

extension GoldPriceStatus {
    var credit: String { "\(sources.joined(separator: " and ")), unofficial" }

    var title: String {
        guard let updated else { return "No gold prices yet" }
        let age = oldListing.map { $0.timeKind == .board ? " · board \($0.age) old" : " · unchanged for \($0.age)" }
        return "\(isStale ? "Stale gold prices" : "Gold prices") · \(updated.formatted(date: .abbreviated, time: .shortened))\(age ?? "")"
    }

    var detail: String {
        if !missing.isEmpty { return "No price for \(missing.joined(separator: ", "))" }
        guard let oldListing else { return "Gold price status" }
        return "The price \(oldListing.timeKind == .board ? "board was last updated" : "last changed") \(oldListing.age) ago"
    }

    /// Something keeps the prices from being current. A price that has not changed for a while is not that.
    var isWorrying: Bool { isStale || !missing.isEmpty || oldListing?.timeKind == .board }
}

extension GoldPriceStatus.OldListing {
    var age: String { days == 1 ? "1 day" : "\(days) days" }
}

/// When the statuses next change just by growing older. The engine decides what is out of date; this only
/// says when to ask it again, from limits it doesn't publish. `MarketStatusAgingTests` compares them.
enum MarketStatusAging {
    static let staleAfter: TimeInterval = 60 * 60
    static let day: TimeInterval = 24 * 60 * 60
    /// The engine calls a price stale once it is older than the limit, not when it is exactly that old.
    private static let margin: TimeInterval = 1

    /// `fetched` are the times the statuses judge staleness by. `listed` are the times whose age in days a
    /// status shows.
    static func nextChange(after now: Date, rates: RateSummary?, fetched: [Date], listed: [Date]) -> Date? {
        var limits = fetched.map { $0.addingTimeInterval(staleAfter) }
        if let staleAt = rates?.staleAt { limits.append(staleAt) }
        limits += listed.map { date in
            let days = max(1, ((now.timeIntervalSince(date) - margin) / day).rounded(.down) + 1)
            return date.addingTimeInterval(days * day)
        }
        return limits.map { $0.addingTimeInterval(margin) }.filter { $0 > now }.min()
    }
}

/// CoinGecko's API terms (4.3, https://www.coingecko.com/en/api_terms) ask for this wording, prominent,
/// legible, and no smaller than 10 points.
struct CoinGeckoCredit: View {
    static let title = "Powered by CoinGecko"
    static let fontSize: CGFloat = 11

    var body: some View {
        Link(Self.title, destination: URL(string: "https://www.coingecko.com")!)
            .font(.system(size: Self.fontSize))
            .underline()
            // In a narrow window the price status shortens before the credit does.
            .fixedSize()
    }
}

extension CoinPriceStatus {
    var title: String {
        guard let updated else { return "No coin prices yet" }
        // The daily table is dated by UTC day; CoinGecko reports a time.
        let date = usesCoinGecko
            ? updated.formatted(date: .abbreviated, time: .shortened)
            : updated.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted, timeZone: .gmt))
        return "\(isStale ? "Stale coin prices" : "Coin prices") · \(date)"
    }

    var detail: String {
        missing.isEmpty ? "Coin price status" : "No price for \(missing.joined(separator: ", "))"
    }
}

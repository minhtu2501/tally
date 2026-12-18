import SwiftUI
import TallyEngine

/// One line about the coin prices in the open note, with the credit CoinGecko asks for beside its data.
struct CoinStatusLine: View {
    let status: CoinPriceStatus

    var body: some View {
        HStack(spacing: 6) {
            Label(status.title, systemImage: status.isStale || !status.missing.isEmpty ? "clock.badge.exclamationmark" : "bitcoinsign.circle")
            if status.usesCoinGecko {
                CoinGeckoCredit()
            }
        }
        .lineLimit(1)
        .help(status.detail)
    }
}

/// One line about the stock prices in the open note.
struct StockStatusLine: View {
    let status: StockPriceStatus

    var body: some View {
        Label("\(status.title) · \(status.credit)",
              systemImage: status.isStale || !status.missing.isEmpty ? "clock.badge.exclamationmark" : "chart.line.uptrend.xyaxis")
            .lineLimit(1)
            .help(status.detail)
    }
}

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

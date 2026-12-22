import Foundation
import TallyEngine

/// What the footer's Rates and Prices button shows: one icon, a one-line summary, and the status lines it
/// opens, for the currency rates and for each kind of market data the open note uses.
struct MarketStatusSummary: Equatable {
    static let label = "Rates and prices"
    static let calmSymbol = "clock"
    static let attentionSymbol = "clock.badge.exclamationmark"

    enum Source: Equatable, CaseIterable { case rates, coins, stocks, gold }

    /// One status line, as the footer used to show it, and what the popover shows under it.
    struct Row: Equatable, Identifiable {
        let source: Source
        let title: String
        let symbol: String
        let help: String
        /// Shown under the line, dimmed: errors, missing prices, and where the data comes from.
        var details: [String] = []
        /// CoinGecko asks to be credited beside its data.
        var showsCoinGeckoCredit = false
        /// Why this source needs attention, in words that fit the button's tooltip, or nil when it is current.
        /// A refresh that failed while the data on hand is still current is no reason; it is in `details`.
        var attention: String?

        var id: Source { source }
    }

    /// Everything the button shows, so the view that draws it has nothing left to decide.
    struct Button: Equatable {
        let label: String
        let symbol: String
        /// The tooltip and the accessibility value.
        let summary: String
    }

    let rows: [Row]
    /// Kept in the footer beside the button while a result on screen comes from a CoinGecko price; see
    /// `CoinGeckoCredit`.
    let showsCoinGeckoCredit: Bool
    /// Shown in the popover when no result uses a coin, since there is no coin line to say so.
    let coinHint: String?

    init(rows: [Row], showsCoinGeckoCredit: Bool = false) {
        self.rows = rows
        self.showsCoinGeckoCredit = showsCoinGeckoCredit
        coinHint = rows.contains { $0.source == .coins }
            ? nil : "Coin prices load when the open note uses a coin, such as 0.5 BTC."
    }

    init(
        rates: RateSummary?, isRefreshingRates: Bool = false, rateError: String? = nil, usage: RateUsage = RateUsage(),
        coins: CoinPriceStatus? = nil, coinError: String? = nil,
        stocks: StockPriceStatus? = nil, stockError: String? = nil,
        gold: GoldPriceStatus? = nil, goldError: String? = nil
    ) {
        self.init(rows: [
            Row(rates: rates, isRefreshing: isRefreshingRates, error: rateError, bundledPairs: usage.bundledPairs),
            coins.map { Row(coins: $0, error: coinError, showsCredit: usage.usesCoinGecko) },
            stocks.map { Row(stocks: $0, error: stockError) },
            gold.map { Row(gold: $0, error: goldError) },
        ].compactMap { $0 }, showsCoinGeckoCredit: usage.usesCoinGecko)
    }

    var button: Button { Button(label: Self.label, symbol: symbol, summary: summary) }

    var needsAttention: Bool { rows.contains { $0.attention != nil } }

    var symbol: String { needsAttention ? Self.attentionSymbol : Self.calmSymbol }

    var summary: String {
        let attention = rows.compactMap(\.attention)
        switch attention.count {
        case 0: return rows.map(\.source) == [.rates] ? "Currency rates are current" : "Rates and prices are current"
        case 1: return attention[0]
        default: return "\(attention.count) price sources need attention"
        }
    }
}

extension MarketStatusSummary.Row {
    /// `bundledPairs` are those the results on screen took from the bundled rates.
    init(rates: RateSummary?, isRefreshing: Bool, error: String?, bundledPairs: [String] = []) {
        let attention: String? = switch rates?.kind {
        case nil: "Loading currency rates"
        case .stale: "Currency rates are stale"
        case .fallback: "Using bundled fallback rates"
        case .unavailable: "Currency rates are unavailable"
        case .current, .cached:
            switch bundledPairs.count {
            case 0: nil
            case 1: "\(bundledPairs[0]) uses a bundled fallback rate"
            default: "\(bundledPairs.count) currency pairs use bundled fallback rates"
            }
        }
        let symbol = if isRefreshing {
            "arrow.clockwise"
        } else if rates != nil, attention != nil {
            MarketStatusSummary.attentionSymbol
        } else {
            "arrow.left.arrow.right"
        }
        var details: [String] = []
        if isRefreshing {
            details.append("Checking for updated rates…")
        } else if let error {
            details.append("Refresh failed. \(error)")
        }
        if !bundledPairs.isEmpty, rates?.kind != .fallback {
            details.append("Not in the downloaded table, so a bundled fallback rate is used: \(bundledPairs.joined(separator: ", ")).")
        }
        details.append("Pairs missing from the downloaded table may use bundled fallback rates.")
        self.init(
            source: .rates, title: rates?.datedTitle ?? "Loading currency rates", symbol: symbol,
            help: "Currency rate status", details: details, attention: attention
        )
    }

    /// `showsCredit` is the footer's, so that the two never disagree.
    init(coins status: CoinPriceStatus, error: String?, showsCredit: Bool) {
        var details: [String] = []
        if let error { details.append("Coin refresh failed. \(error)") }
        if !status.missing.isEmpty { details.append(status.detail) }
        let worrying = status.isStale || !status.missing.isEmpty
        self.init(
            source: .coins, title: status.title,
            symbol: worrying ? MarketStatusSummary.attentionSymbol : "bitcoinsign.circle",
            help: status.detail, details: details, showsCoinGeckoCredit: showsCredit,
            attention: Self.attention(
                updated: status.updated, isStale: status.isStale, missing: status.missing, noun: "coin prices"
            )
        )
    }

    init(stocks status: StockPriceStatus, error: String?) {
        var details: [String] = []
        if let error { details.append("Stock refresh failed. \(error)") }
        if !status.missing.isEmpty { details.append(status.detail) }
        details.append("Stocks on HNX and UPCoM come from VNDirect, and others from Yahoo Finance. Both are unofficial and may be delayed. Each ticker typed with $ in the open note is sent to the one that has it.")
        let worrying = status.isStale || !status.missing.isEmpty
        self.init(
            source: .stocks, title: "\(status.title) · \(status.credit)",
            symbol: worrying ? MarketStatusSummary.attentionSymbol : "chart.line.uptrend.xyaxis",
            help: status.detail, details: details,
            attention: Self.attention(
                updated: status.updated, isStale: status.isStale, missing: status.missing, noun: "stock prices"
            )
        )
    }

    init(gold status: GoldPriceStatus, error: String?) {
        var details: [String] = []
        if let error { details.append("Gold refresh failed. \(error)") }
        if !status.missing.isEmpty { details.append(status.detail) }
        details.append("Gold prices are PNJ’s listed prices for SJC bars and 999.9 rings, from its public price board. It is unofficial and may be delayed.")
        let oldBoard = status.oldListing.flatMap { $0.timeKind == .board ? "The gold price board is \($0.age) old" : nil }
        let attention = Self.attention(
            updated: status.updated, isStale: status.isStale, missing: status.missing, other: oldBoard, noun: "gold prices"
        )
        self.init(
            source: .gold, title: "\(status.title) · \(status.credit)",
            symbol: status.isWorrying ? MarketStatusSummary.attentionSymbol : "scalemass",
            help: status.detail, details: details, attention: attention
        )
    }

    /// The most pressing reason prices of one kind are not current, or nil when they are.
    private static func attention(
        updated: Date?, isStale: Bool, missing: [String], other: String? = nil, noun: String
    ) -> String? {
        if updated == nil { return "No \(noun) yet" }
        if isStale { return "\(noun.prefix(1).uppercased())\(noun.dropFirst()) are stale" }
        if !missing.isEmpty { return "No price for \(missing.joined(separator: ", "))" }
        return other
    }
}

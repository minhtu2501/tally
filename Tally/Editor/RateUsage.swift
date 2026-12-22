import Foundation
import TallyEngine

/// Which rates and prices the results on screen were worked out with, as far as the footer and its popover
/// have to say it.
struct RateUsage: Equatable, Sendable {
    /// The coins, tickers and gold behind the results, and those that keep a line from having one because
    /// they have no price yet.
    var symbols = MarketSymbols()
    /// Whether a result was worked out from a CoinGecko price.
    var usesCoinGecko = false
    /// The pairs that came from the rates bundled with the app, such as `GBP to USD`, in the order used.
    var bundledPairs: [String] = []
}

extension RateUsage {
    private struct Pair: Hashable { let source, destination: String }

    /// What the `lines` of a note used, evaluated with `rates`. A line speaks for itself only: while
    /// `presentation` shows its result, everything it used counts. Without a result, only what it still
    /// needs a price for does, so a line that is wrong counts for nothing.
    init(of lines: [LineResult], shownBy presentation: EditorPresentation, rates: any ExchangeRateProviding) {
        // One lookup of each pair, in order. All lookups of a pair in one pass have the same answer.
        var pairs: [RateLookup] = []
        var seen: Set<Pair> = []
        var nextResult = 0
        // By index, since copying a whole line result costs more than all of this.
        for index in lines.indices {
            let isShown = nextResult < presentation.results.count
                && presentation.results[nextResult].lineOffset == lines[index].line.utf16Offset
            if isShown { nextResult += 1 }
            for lookup in lines[index].rates where isShown || lookup.rate == nil {
                if seen.insert(Pair(source: lookup.source, destination: lookup.destination)).inserted { pairs.append(lookup) }
            }
            // An amount of a coin, such as `0.5 BTC`, uses the coin without needing its price.
            if isShown, case .value(.money(_, let code)) = lines[index].kind, CoinCatalog.isCoin(code) { symbols.coins.insert(code) }
            for stock in lines[index].stocks where isShown || stock.quote == nil { symbols.tickers.insert(stock.ticker) }
            for gold in lines[index].gold where isShown || gold.quote == nil { symbols.gold.insert(gold.measure.type) }
        }

        var priced: Set<String> = []
        for pair in pairs {
            let coins = [pair.source, pair.destination].filter(CoinCatalog.isCoin)
            symbols.coins.formUnion(coins)
            if pair.rate != nil { priced.formUnion(coins) }
            if pair.rate?.source == .fallback { bundledPairs.append("\(pair.source) to \(pair.destination)") }
        }
        if !priced.isEmpty, let snapshot = rates as? ExchangeRateSnapshot {
            usesCoinGecko = snapshot.coinStatus(for: priced).usesCoinGecko
        }
    }
}

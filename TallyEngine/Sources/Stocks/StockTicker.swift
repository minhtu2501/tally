import Foundation

public enum StockMarket: String, Codable, Sendable {
    case vietnam = "VN"
    case unitedStates = "US"
}

/// Who supplies a stock's price.
public enum StockProvider: String, CaseIterable, Sendable {
    case yahoo = "Yahoo Finance"
    case vndirect = "VNDirect"

    public var name: String { rawValue }
}

/// A ticker typed with `$`, such as `$FPT`, `$VNM.US`, or `$BRK-B`.
public struct StockTicker: Hashable, Sendable, CustomStringConvertible {
    /// Uppercase, with a share class after a hyphen: `BRK-B`.
    public let symbol: String
    /// The market the user named, or nil to let Tally choose.
    public let market: StockMarket?

    public var description: String { "$\(symbol)" + (market.map { ".\($0.rawValue)" } ?? "") }

    /// Where to look, best first. Vietnamese stock tickers have exactly three characters.
    var candidateMarkets: [StockMarket] {
        if let market { return [market] }
        if VietnameseListings.company(symbol) != nil {
            // These are certainly Vietnamese, so an unrelated US stock is never shown instead,
            // except for companies better known than the Vietnamese one.
            return VietnameseListings.alsoInSP500.contains(symbol) ? [.unitedStates] : [.vietnam]
        }
        return symbol.count == 3 ? [.vietnam, .unitedStates] : [.unitedStates]
    }

    /// Every candidate market of a ticker has the same provider.
    public var provider: StockProvider {
        candidateMarkets == [.vietnam] && VietnameseListings.company(symbol) != nil ? .vndirect : .yahoo
    }

    /// Reads a ticker at the start of `text`. The `$` must touch an uppercase letter, and a lowercase
    /// letter anywhere in the word makes it ordinary text.
    static func scan(_ text: Substring) -> (ticker: StockTicker, length: Int)? {
        guard text.first == "$", let match = text.prefixMatch(of: pattern) else { return nil }
        if let next = text[match.range.upperBound...].first, next.isLetter || next.isNumber || next == "_" { return nil }
        let shareClass = match.output.2.map { "-\($0)" } ?? ""
        let ticker = StockTicker(
            symbol: match.output.1 + shareClass,
            market: match.output.3.flatMap { StockMarket(rawValue: String($0)) }
        )
        return (ticker, text.distance(from: match.range.lowerBound, to: match.range.upperBound))
    }

    nonisolated(unsafe) private static let pattern =
        #/\$([A-Z][A-Z0-9]{0,9})(?:[.\-]([A-Z])(?![\p{L}\p{N}_]))?(?:\.(VN|US)(?![\p{L}\p{N}_]))?/#
}

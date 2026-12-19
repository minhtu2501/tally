import Foundation

/// Follows which lines of a document depend on a coin or stock price, through variables, `prev`,
/// references, and totals. Feed it every parsed line in order.
struct MarketUsage {
    /// Coin symbols read so far, whether or not a price was available.
    private(set) var coins: Set<String> = []
    /// Tickers read so far, whether or not a price was available.
    private(set) var tickers: Set<StockTicker> = []
    /// The tickers written on the line visited last, in order.
    private(set) var lineTickers: [StockTicker] = []
    private var assigned: [String: Bool] = [:]
    private var previous = false
    private var section = false
    /// The same for each `#tag` and each line so far.
    private var tags: Set<String> = []
    private var lines: [Bool] = []

    /// Returns whether the line's value depends on a market price. `succeeded` is false when the line
    /// produced no value, which leaves variables and `prev` as they were.
    mutating func visit(_ line: ParsedLine, succeeded: Bool = true) -> Bool {
        lineTickers = []
        let depends = visit(line, succeeded)
        lines.append(depends)
        return depends
    }

    private mutating func visit(_ line: ParsedLine, _ succeeded: Bool) -> Bool {
        switch line.kind {
        case .expression(let expression):
            let depends = read(expression)
            if succeeded { record(depends, from: line) }
            return depends
        case .assignment(let name, let expression):
            let depends = read(expression)
            if succeeded {
                record(depends, from: line)
                assigned[name] = depends
            }
            return depends
        case .aggregate:
            if succeeded { previous = section }
            return section
        case .blank:
            section = false
            return false
        case .comment, .header, .error:
            return false
        }
    }

    /// What a note needs prices for.
    static func symbols(in document: String, parser: any Parser) -> MarketSymbols {
        // Most notes mention no coin or ticker at all, so skip parsing them.
        guard document.contains("$") || CoinCatalog.coins.contains(where: { document.contains($0.symbol) }) else {
            return MarketSymbols()
        }
        var usage = MarketUsage()
        for line in SourceLine.split(document) { _ = usage.visit(parser.parse(line)) }
        return MarketSymbols(coins: usage.coins, tickers: usage.tickers)
    }

    private mutating func record(_ depends: Bool, from line: ParsedLine) {
        previous = depends
        // A line with a tag total never counts toward another total.
        guard depends, !line.usesTagTotal else { return }
        section = true
        tags.formUnion(line.tags)
    }

    private mutating func read(_ expression: Expression) -> Bool {
        switch expression.kind {
        case .number, .date:
            return false
        case .stock(let ticker):
            tickers.insert(ticker)
            if !lineTickers.contains(ticker) { lineTickers.append(ticker) }
            return true
        case .variable(let name):
            if let depends = assigned[name] { return depends }
            guard let target = LineReference.target(of: name), lines.indices.contains(target - 1) else { return false }
            return lines[target - 1]
        case .tagTotal(_, let tag):
            return tags.contains(tag)
        case .previous:
            return previous
        case .unary(_, let operand), .percentage(let operand), .quantity(let operand, _):
            return read(operand)
        case .binary(_, let left, let right), .percentOf(let left, let right), .percentRatio(let left, let right),
             .percentChange(let left, let right, _):
            let first = read(left)
            return read(right) || first
        case .money(let operand, let code):
            let coin = use(code)
            return read(operand) || coin
        case .conversion(let operand, let target):
            var depends = read(operand)
            if let coin = CoinCatalog.bareCoin(operand, convertedTo: target), use(coin) { depends = true }
            switch target {
            case .currency(let code), .symbol(let code): return use(code) || depends
            case .unit, .timeZone: return depends
            }
        case .finance(_, let principal, let annualRate, let term, _, let compoundingPeriod):
            let first = read(principal)
            let second = read(annualRate)
            let third = read(term)
            let fourth = compoundingPeriod.map { read($0.amount) } ?? false
            return fourth || third || second || first
        }
    }

    /// Notes a coin unless the user gave its name to something else.
    private mutating func use(_ code: String) -> Bool {
        guard CoinCatalog.isCoin(code), assigned[code] != false else { return false }
        coins.insert(code)
        return true
    }
}

extension CoinCatalog {
    /// `BTC to USD` asks for the price of one coin. The destination must be a currency or coin
    /// spelled as the parser accepts it, so `LINK in bio` and `LINK to try` stay note text.
    static func bareCoin(_ operand: Expression, convertedTo target: ConversionTarget) -> String? {
        guard case .variable(let name) = operand.kind, isCoin(name) else { return nil }
        switch target {
        case .currency(let code), .symbol(let code):
            return isCoin(code) || isoCodes.contains(code) ? name : nil
        case .unit, .timeZone:
            return nil
        }
    }

    private static let isoCodes = Set(Locale.Currency.isoCurrencies.map(\.identifier))
}

/// The coins and tickers a note needs prices for.
public struct MarketSymbols: Equatable, Sendable {
    public var coins: Set<String> = []
    public var tickers: Set<StockTicker> = []

    public init(coins: Set<String> = [], tickers: Set<StockTicker> = []) {
        self.coins = coins
        self.tickers = tickers
    }
}

public extension TallyParser {
    func marketSymbols(in document: String) -> MarketSymbols { MarketUsage.symbols(in: document, parser: self) }
}

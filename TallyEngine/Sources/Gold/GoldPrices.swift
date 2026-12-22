import Foundation

/// The kinds of Vietnamese gold Tally prices.
public enum GoldType: String, Codable, CaseIterable, Sendable {
    /// SJC gold bars, the reference price in Vietnam.
    case sjcBar = "SJC"
    /// Plain 999.9 rings.
    case ring = "ring"

    public var name: String {
        switch self {
        case .sjcBar: "SJC gold bars"
        case .ring: "9999 gold rings"
        }
    }
}

/// Which of a shop's two listed prices a line uses.
public enum GoldSide: Equatable, Sendable {
    /// What a buyer pays the shop, its listed selling price (`bán ra`).
    case sell
    /// What the shop pays for gold (`mua vào`).
    case buy
}

/// Vietnamese gold weights. They only mean this inside a gold phrase, such as `2 chỉ vàng`.
public enum GoldWeight: String, CaseIterable, Sendable {
    case luong = "lượng"
    case cay = "cây"
    case chi = "chỉ"
    case phan = "phân"

    /// Each `lượng` is 37.5 g, ten `chỉ`, or a hundred `phân`. A `cây` is a `lượng`.
    public var perLuong: Decimal {
        switch self {
        case .luong, .cay: 1
        case .chi: Decimal(1) / 10
        case .phan: Decimal(1) / 100
        }
    }

    public var grams: Decimal { perLuong * Decimal(string: "37.5")! }

    /// The weight with its result unit, for `50tr sang chỉ vàng`.
    public var unit: Unit { Unit(symbol: rawValue, dimension: .mass) }
}

/// The price of one weight of one kind of gold, on one side: the `chỉ vàng SJC` in `2 chỉ vàng SJC`.
public struct GoldMeasure: Equatable, Sendable {
    public let type: GoldType
    public let side: GoldSide
    public let weight: GoldWeight

    public init(type: GoldType = .sjcBar, side: GoldSide = .sell, weight: GoldWeight = .luong) {
        self.type = type
        self.side = side
        self.weight = weight
    }
}

/// A shop's two prices for one kind of gold, in dong per lượng.
public struct GoldQuote: Codable, Equatable, Sendable {
    /// What a source's time says.
    public enum TimeKind: String, Codable, Sendable {
        /// When the source last updated its board, whichever price changed.
        case board
        /// When this price last changed. It was still listed when Tally fetched it.
        case lastChange
    }

    public let type: GoldType
    /// The product as the source names it, such as `Vàng miếng SJC 999.9`.
    public let product: String
    public let buy: Decimal
    public let sell: Decimal
    /// Who listed the price.
    public let source: String
    /// The source's own time for the price. `timeKind` says what it means.
    public let asOf: Date
    public let timeKind: TimeKind
    /// When the source last updated its board, if it says so.
    public let boardTime: Date?
    /// When Tally fetched it.
    public let fetched: Date

    public init(
        type: GoldType, product: String, buy: Decimal, sell: Decimal, source: String,
        asOf: Date, timeKind: TimeKind, boardTime: Date? = nil, fetched: Date
    ) {
        self.type = type
        self.product = product
        self.buy = buy
        self.sell = sell
        self.source = source
        self.asOf = asOf
        self.timeKind = timeKind
        self.boardTime = timeKind == .board ? asOf : boardTime
        self.fetched = fetched
    }

    public func price(_ side: GoldSide) -> Decimal { side == .sell ? sell : buy }
}

/// What is known about the gold a line prices.
public struct GoldLookup: Equatable, Sendable {
    public let measure: GoldMeasure
    /// Nil when the gold has no price yet.
    public let quote: GoldQuote?

    public init(measure: GoldMeasure, quote: GoldQuote?) {
        self.measure = measure
        self.quote = quote
    }

    /// Shown when the pointer rests on the result, like a stock's details.
    public func explanation(locale: Locale, timeZone: TimeZone = .current) -> String {
        guard let quote else { return "No price for \(measure.type.name) yet." }
        func dong(_ amount: Decimal) -> String {
            "\(amount.formatted(.number.precision(.fractionLength(0)).locale(locale))) ₫"
        }
        let time = quote.asOf.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened, locale: locale, timeZone: timeZone))
        let side = measure.side == .sell ? "selling price (bán ra)" : "buying price (mua vào)"
        return """
            Gold: \(measure.type.name), \(quote.product)
            Sell \(dong(quote.sell)) · buy \(dong(quote.buy)) per lượng
            \(quote.timeKind == .board ? "Board updated" : "Price last changed") \(time)
            Uses the \(side)
            \(quote.source), unofficial, may be delayed
            """
    }
}

/// Supplies gold prices from a local snapshot. Requests stay outside evaluation.
public protocol GoldPriceProviding: Sendable {
    func quote(for type: GoldType) -> GoldQuote?
}

/// What the rate status says about the gold a note uses.
public struct GoldPriceStatus: Equatable, Sendable {
    /// A price that is more than a day old by the source's own time, however recently Tally fetched it.
    public struct OldListing: Equatable, Sendable {
        public let timeKind: GoldQuote.TimeKind
        public let days: Int
    }

    /// Prices refresh every few minutes while a note uses gold, so an hour means refreshing fails.
    static let staleAfter: TimeInterval = 60 * 60
    private static let day: TimeInterval = 24 * 60 * 60

    /// The oldest fetch in use, or nil when no gold the note uses has a price.
    public let updated: Date?
    public let isStale: Bool
    /// The oldest board in use, when it is more than a day old, or else the price that last changed longest ago.
    public let oldListing: OldListing?
    /// Kinds of gold without a price.
    public let missing: [String]
    /// Who listed the prices in use, or the source Tally asks when there are none.
    public let sources: [String]

    init(quotes: [GoldQuote], missing: [String], now: Date) {
        updated = quotes.map(\.fetched).min()
        isStale = updated.map { now.timeIntervalSince($0) > Self.staleAfter } ?? false
        func old(_ timeKind: GoldQuote.TimeKind, _ dates: [Date]) -> OldListing? {
            guard let age = dates.min().map(now.timeIntervalSince), age > Self.day else { return nil }
            return OldListing(timeKind: timeKind, days: Int(age / Self.day))
        }
        // An old board means its prices may be wrong; an unchanged price is only worth saying.
        oldListing = old(.board, quotes.compactMap(\.boardTime)) ?? old(.lastChange, quotes.map(\.asOf))
        self.missing = missing
        let names = Set(quotes.map(\.source))
        sources = names.isEmpty ? [PNJGold.name] : names.sorted()
    }
}

/// Every gold price known, reusable across a document pass.
public struct GoldSnapshot: GoldPriceProviding, Equatable {
    var quotes: [GoldType: GoldQuote] = [:]

    public init() {}

    public func quote(for type: GoldType) -> GoldQuote? { quotes[type] }

    public func status(for types: Set<GoldType>, now: Date = .now) -> GoldPriceStatus {
        let used = GoldType.allCases.filter(types.contains)
        return GoldPriceStatus(
            quotes: used.compactMap { quotes[$0] }, missing: used.filter { quotes[$0] == nil }.map(\.name), now: now
        )
    }
}

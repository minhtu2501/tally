import Foundation

/// The boards are unofficial and can change without notice, so Tally uses a price only when nothing about
/// it looks wrong. A rejected price is no price from that board; it is never corrected, shown or cached.
extension GoldQuote {
    private static let day: TimeInterval = 24 * 60 * 60
    /// A board that was last updated longer ago than this is no longer live. The same for every board.
    private static let longestSilence = 30 * day
    /// Shops list a selling price about 3% above their buying price.
    private static let widestSpread = Decimal(1) / 10
    /// How far a selling price may be from world gold. Vietnamese gold has cost up to about a third more; a
    /// mistaken unit is ten times off.
    private static let nearWorld: ClosedRange<Decimal> = (Decimal(1) / 2)...2
    /// Selling prices per lượng Tally accepts without a recent world price.
    private static let usual: ClosedRange<Decimal> = 40_000_000...500_000_000

    /// Whether the two prices can belong together.
    var hasSoundPrices: Bool {
        buy.isFinite && sell.isFinite && buy > 0 && buy <= sell
            && DecimalArithmetic.divide(sell - buy, sell) <= Self.widestSpread
    }

    /// Whether the selling price is on the scale of `world` gold or, without it, in the usual range.
    func isInScale(world: Decimal?) -> Bool {
        guard let world else { return Self.usual.contains(sell) }
        return Self.nearWorld.contains(DecimalArithmetic.divide(sell, world))
    }

    /// World gold in dong per lượng from the daily currency table, or nil when its date is over a week ago
    /// or after tomorrow.
    static func worldPrice(in rates: ExchangeRateSnapshot?, at now: Date) -> Decimal? {
        // A table is dated by its UTC day, so one from seven days ago is up to eight days old.
        guard let rate = rates?.rate(from: "XAU", to: "VND"), rate.multiplier > 0,
              (-day..<8 * day).contains(now.timeIntervalSince(rate.asOf)) else { return nil }
        // `XAU` is a troy ounce.
        let ouncesPerLuong = DecimalArithmetic.divide(GoldWeight.luong.grams, Decimal(string: "31.1034768")!)
        return DecimalArithmetic.multiply(rate.multiplier, ouncesPerLuong)
    }

    /// The rows of one board, at most one for each kind. A kind listed twice with different prices, or with
    /// prices that cannot belong together, has none. Throws when nothing is left, or when the board is too
    /// old by `boardTime`, its own time if it has a readable one.
    static func sound(_ rows: [GoldQuote], boardTime: Date?, now: Date) throws -> [GoldQuote] {
        // A small allowance covers a Mac clock that runs behind; a later date would pin a price forever.
        func isPast(_ date: Date) -> Bool { date.timeIntervalSince(now) < day }
        let isLive = boardTime.map { isPast($0) && now.timeIntervalSince($0) <= longestSilence } ?? true
        let sound = GoldType.allCases.compactMap { type -> GoldQuote? in
            let listed = rows.filter { $0.type == type }
            guard let first = listed.first, first.hasSoundPrices, isPast(first.asOf),
                  listed.allSatisfy({ $0.buy == first.buy && $0.sell == first.sell }) else { return nil }
            return first
        }
        guard isLive, !sound.isEmpty else { throw NoUsableGoldPrice() }
        return sound
    }
}

struct NoUsableGoldPrice: LocalizedError {
    var errorDescription: String? { "The price board lists no usable price." }
}

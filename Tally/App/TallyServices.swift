import Foundation
import TallyEngine

enum TallyServices {
    /// `numberLocale` is the Number Format setting; nil follows the macOS Region for both reading
    /// and showing numbers, so a Vietnamese Mac reads `4,8` as 4.8 and `280.000` as 280000.
    static func make(
        snapshot: ExchangeRateSnapshot, stocks: StockSnapshot = StockSnapshot(), gold: GoldSnapshot = GoldSnapshot(),
        precision: Int, numberLocale: Locale? = nil
    ) -> TallyEditor.Services {
        TallyEditor.Services(
            evaluator: TallyEvaluator(parser: TallyParser(locale: numberLocale ?? .current)),
            context: EvaluationContext(
                units: TallyUnits(),
                exchangeRates: snapshot,
                dates: CalendarDateEvaluator(),
                clock: SystemEvaluationClock(),
                timeZones: SystemTimeZoneProvider(),
                stocks: stocks,
                gold: gold
            ),
            formatter: ResultsFormatter(base: TallyFormatter(precision: precision), numberLocale: numberLocale)
        )
    }
}

private struct ResultsFormatter: ValueFormatting {
    let base: TallyFormatter
    let numberLocale: Locale?

    func format(_ value: Value, locale: Locale, isMarketDerived: Bool) -> String {
        if case .date = value { return base.format(value, locale: locale) }
        return base.format(value, locale: numberLocale ?? locale, isMarketDerived: isMarketDerived)
    }

    func fractionDigits(for value: Value, isMarketDerived: Bool) -> Int? {
        base.fractionDigits(for: value, isMarketDerived: isMarketDerived)
    }

    func numberLocale(for locale: Locale) -> Locale { numberLocale ?? locale }
}

struct RateSummary {
    enum Kind { case current, cached, stale, fallback, unavailable }

    let kind: Kind
    let date: Date?

    init(snapshot: ExchangeRateSnapshot, now: Date = .now) {
        // Each upstream table and the bundled fallback contains the USD base quote.
        guard let rate = snapshot.rate(from: "USD", to: "USD") else {
            kind = .unavailable
            date = nil
            return
        }
        date = rate.asOf
        if rate.source == .fallback {
            kind = .fallback
        } else {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = .gmt
            let age = calendar.dateComponents([.day], from: rate.asOf, to: calendar.startOfDay(for: now)).day ?? 0
            kind = age > 2 ? .stale : (rate.source == .cache ? .cached : .current)
        }
    }

    var title: String {
        switch kind {
        case .current: "Currency rates"
        case .cached: "Cached rates"
        case .stale: "Stale rates"
        case .fallback: "Bundled fallback rates"
        case .unavailable: "Rates unavailable"
        }
    }

    var datedTitle: String {
        guard let date else { return title }
        let style = Date.FormatStyle(date: .abbreviated, time: .omitted, timeZone: .gmt)
        return "\(title) · \(date.formatted(style))"
    }
}

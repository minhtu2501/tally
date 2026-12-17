import Foundation
import TallyEngine

/// The acceptance environment with fixed sample USD and EUR rates to VND.
enum VietnameseNotesEnvironment {
    static let usdToVND = fixtureDecimal("26119.89")
    static let eurToVND = fixtureDecimal("27893.08")

    static var context: EvaluationContext {
        let base = AcceptanceEnvironment.context(units: TallyUnits(), dates: CalendarDateEvaluator())
        return EvaluationContext(
            units: base.units, exchangeRates: Rates(), dates: base.dates,
            clock: base.clock, timeZones: base.timeZones
        )
    }

    private struct Rates: ExchangeRateProviding {
        func rate(from source: String, to destination: String) -> ExchangeRate? {
            let multiplier: Decimal
            switch (source, destination) {
            case ("USD", "VND"): multiplier = VietnameseNotesEnvironment.usdToVND
            case ("EUR", "VND"): multiplier = VietnameseNotesEnvironment.eurToVND
            case ("JPY", "VND"): multiplier = fixtureDecimal("166.5")
            default: return nil
            }
            return ExchangeRate(multiplier: multiplier, asOf: AcceptanceEnvironment.now, source: .cache)
        }
    }
}

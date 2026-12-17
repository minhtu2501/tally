import Foundation
import TallyEngine

enum AcceptanceEnvironment {
    // Wednesday, 2025-01-15 23:30 UTC. It is already Thursday in Tokyo.
    static let now = Date(timeIntervalSince1970: 1_736_983_800)

    /// Use the production unit and date services with fixed external inputs.
    static func context(units: any UnitProviding, dates: any DateEvaluating) -> EvaluationContext {
        EvaluationContext(
            units: units,
            exchangeRates: RateSnapshot(),
            dates: dates,
            clock: FixedClock(),
            timeZones: FixedTimeZones()
        )
    }

    private struct FixedClock: EvaluationClock {
        let now = AcceptanceEnvironment.now
    }

    private struct RateSnapshot: ExchangeRateProviding {
        func rate(from sourceCurrencyCode: String, to destinationCurrencyCode: String) -> ExchangeRate? {
            let multiplier: Decimal
            switch (sourceCurrencyCode, destinationCurrencyCode) {
            case ("USD", "VND"): multiplier = 25_000
            case ("VND", "USD"): multiplier = fixtureDecimal("0.00004")
            default: return nil
            }
            return ExchangeRate(multiplier: multiplier, asOf: AcceptanceEnvironment.now, source: .fallback)
        }
    }

    private struct FixedTimeZones: TimeZoneProviding {
        let defaultTimeZone = TimeZone.gmt

        func timeZone(for identifier: String) -> TimeZone? {
            switch identifier.lowercased() {
            case "tokyo", "asia/tokyo": return TimeZone(identifier: "Asia/Tokyo")
            case "pst", "america/los_angeles": return TimeZone(identifier: "America/Los_Angeles")
            case "ict", "asia/ho_chi_minh": return TimeZone(identifier: "Asia/Ho_Chi_Minh")
            case "gmt", "utc": return .gmt
            default: return nil
            }
        }
    }
}

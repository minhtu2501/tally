import Foundation

/// An immutable, local provider that can be reused across an entire document pass.
public struct ExchangeRateSnapshot: ExchangeRateProviding {
    private let table: USDRateTable?
    private let source: ExchangeRate.Source

    init(table: USDRateTable?, source: ExchangeRate.Source) {
        self.table = table
        self.source = source
    }

    public func rate(from sourceCurrencyCode: String, to destinationCurrencyCode: String) -> ExchangeRate? {
        let from = sourceCurrencyCode.uppercased()
        let to = destinationCurrencyCode.uppercased()
        return table?.rate(from: from, to: to, source: source)
            ?? USDRateTable.fallback.rate(from: from, to: to, source: .fallback)
    }
}

struct USDRateTable: Sendable {
    let asOf: Date
    let quotes: [String: Decimal]

    // Rounded quotes from the upstream USD table published on 2025-01-01.
    static let fallback = USDRateTable(asOf: Date(timeIntervalSince1970: 1_735_689_600), quotes: [
        "USD": 1,
        "VND": 25_481,
        "EUR": Decimal(966) / 1_000,
        "GBP": Decimal(799) / 1_000,
        "JPY": Decimal(1_573) / 10,
        "CAD": Decimal(1_439) / 1_000,
        "AUD": Decimal(1_616) / 1_000,
    ])

    func rate(from: String, to: String, source: ExchangeRate.Source) -> ExchangeRate? {
        guard let base = quotes[from], let target = quotes[to] else { return nil }
        let multiplier = target / base
        guard multiplier.isFinite, multiplier > 0 else { return nil }
        return ExchangeRate(multiplier: multiplier, asOf: asOf, source: source)
    }
}

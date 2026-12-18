#if DEBUG
import SwiftUI
import TallyEngine

struct EditorDevelopmentPreview: View {
    @State private var document = """
        ## Market list
        price = 20
        price * 3
        5 as a % of 20
        5 km in miles
        100 USD in VND

        // Try changing the text or clicking a result.
        invalid expression
        """

    private static let services: TallyEditor.Services = {
        let fixtures = PreviewEngine()
        return TallyEditor.Services(
            evaluator: fixtures,
            context: EvaluationContext(units: fixtures, exchangeRates: fixtures, dates: fixtures, clock: fixtures, timeZones: fixtures),
            formatter: fixtures
        )
    }()

    var body: some View {
        TallyEditor(document: $document, services: Self.services)
            .frame(minWidth: 440, minHeight: 270)
    }
}

/// Deterministic examples for exercising presentation before the engine is wired in.
private struct PreviewEngine: Evaluator, ValueFormatting, UnitProviding, ExchangeRateProviding,
    DateEvaluating, EvaluationClock, TimeZoneProviding {
    var now: Date { Date(timeIntervalSince1970: 0) }
    var defaultTimeZone: TimeZone { .gmt }

    func evaluate(_ document: String, context: EvaluationContext) throws -> [LineResult] {
        try SourceLine.split(document).map { line in
            try Task.checkCancellation()
            let input = line.text.trimmingCharacters(in: .whitespaces)
            let range = SourceRange(location: 0, length: line.text.utf16.count)
            switch input {
            case "":
                return LineResult(line: line, kind: .blank)
            case let text where text.hasPrefix("##"):
                return LineResult(line: line, kind: .header, tokens: [Token(kind: .header, range: range)])
            case let text where text.hasPrefix("//") || text.hasPrefix("#"):
                return LineResult(line: line, kind: .comment, tokens: [Token(kind: .comment, range: range)])
            case "price = 20":
                return value(.number(20), on: line)
            case "price * 3":
                return value(.number(60), on: line)
            case "5 as a % of 20":
                return value(.percentage(Decimal(25) / 100), on: line)
            case "5 km in miles":
                return value(.quantity(Decimal(3107) / 1000, unit: TallyEngine.Unit(symbol: "mi", dimension: .length)), on: line)
            case "100 USD in VND":
                return value(.money(2_500_000, currencyCode: "VND"), on: line)
            default:
                return LineResult(line: line, kind: .error(Diagnostic(message: "No preview fixture", range: range)))
            }
        }
    }

    private func value(_ value: Value, on line: SourceLine) -> LineResult {
        let tokens = line.text.ranges(of: #/[0-9]+/#).map { match in
            let range = NSRange(match, in: line.text)
            return Token(kind: .number, range: SourceRange(location: range.location, length: range.length))
        }
        return LineResult(line: line, kind: .value(value), tokens: tokens)
    }

    func format(_ value: Value, locale: Locale, isMarketDerived: Bool) -> String {
        switch value {
        case let .number(amount): amount.formatted(.number.locale(locale))
        case let .percentage(fraction): fraction.formatted(.percent.locale(locale))
        case let .quantity(amount, unit): "\(amount.formatted(.number.locale(locale))) \(unit.symbol)"
        case let .money(amount, code): "\(amount.formatted(.number.locale(locale))) \(code)"
        case let .date(date): date.instant.formatted(.dateTime.locale(locale))
        }
    }

    func unit(for symbol: String) -> TallyEngine.Unit? { nil }
    func convert(_ amount: Decimal, from source: TallyEngine.Unit, to destination: TallyEngine.Unit) throws -> Decimal {
        throw Unavailable.provider
    }
    func rate(from sourceCurrencyCode: String, to destinationCurrencyCode: String) -> ExchangeRate? { nil }
    func resolve(_ expression: DateExpression, now: Date, timeZones: any TimeZoneProviding) throws -> ZonedDate {
        throw Unavailable.provider
    }
    func adding(_ amount: Decimal, unit: TallyEngine.Unit, to date: ZonedDate, units: any UnitProviding) throws -> ZonedDate {
        throw Unavailable.provider
    }
    func seconds(from start: ZonedDate, to end: ZonedDate) -> Decimal {
        Decimal(end.instant.timeIntervalSince(start.instant))
    }
    func timeZone(for identifier: String) -> TimeZone? { TimeZone(identifier: identifier) }

    private enum Unavailable: Error {
        case provider
    }
}

#Preview {
    EditorDevelopmentPreview()
}
#endif

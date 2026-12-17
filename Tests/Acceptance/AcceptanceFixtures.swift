import Foundation
import TallyEngine

enum ExpectedLine: Equatable {
    case number(Decimal)
    case percentage(Decimal)
    case quantity(Decimal, destination: String, dimension: UnitDimension, accuracy: Decimal = 0)
    case money(Decimal, currency: String)
    case date(unixSeconds: Int, zone: String)
    case blank
    case comment
    case header
    case diagnostic
    case diagnosticAt(SourceRange)

    static func number(_ literal: String) -> Self { .number(fixtureDecimal(literal)) }
    static func percentage(_ literal: String) -> Self { .percentage(fixtureDecimal(literal)) }
}

func fixtureDecimal(_ literal: String) -> Decimal {
    guard let value = Decimal(string: literal, locale: Locale(identifier: "en_US_POSIX")) else {
        preconditionFailure("Invalid fixture decimal: \(literal)")
    }
    return value
}

struct AcceptanceFixture {
    let id: String
    let document: String
    let expected: [ExpectedLine]

    init(_ id: String, _ document: String, _ expected: ExpectedLine) {
        self.init(id, document, [expected])
    }

    init(_ id: String, _ document: String, _ expected: [ExpectedLine]) {
        self.id = id
        self.document = document
        self.expected = expected
    }
}

enum AcceptanceFixtures {
    static let all = arithmetic + documents + percentages + conversions + datesAndCurrency + notes
}

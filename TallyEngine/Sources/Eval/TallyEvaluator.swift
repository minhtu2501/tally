import Foundation

public struct TallyEvaluator: Evaluator {
    private let parser: any Parser

    public init(parser: any Parser) {
        self.parser = parser
    }

    public func evaluate(_ document: String, context: EvaluationContext) throws -> [LineResult] {
        try Task.checkCancellation()
        let lines = SourceLine.split(document)
        let note = try ParsedNote(lines, parser: parser)
        var pass = EvaluationPass(context: context, now: context.clock.now, assignedNames: note.assignedNames)
        var usage = MarketUsage()
        var results: [LineResult] = []
        results.reserveCapacity(lines.count)
        for (line, parsed) in zip(lines, note.lines) {
            try Task.checkCancellation()
            var references = pass.references(of: parsed, on: line)
            var kind = LineResult.Kind.comment
            var emptyReason: String?
            var isText = false
            pass.settlement = nil
            pass.lunar = nil
            pass.words = nil
            pass.wordsUnavailable = nil
            pass.salary = nil
            pass.salaryFailed = false
            do {
                kind = try pass.evaluate(parsed, on: line)
                if case .error = kind, parsed.fallsBackToText, !pass.salaryFailed {
                    kind = .comment
                    isText = true
                }
            } catch let empty as EmptyResult {
                isText = parsed.isHeadingWithoutResult
                if !isText { emptyReason = empty.reason }
            } catch is FallbackToText {
                kind = .comment
                isText = true
            }
            // A lunar phrase on a reference that is not a date is text, its reference uncolored.
            if isText, parsed.lunarDisplay != nil { references = [] }
            var succeeded = false
            if case .value = kind { succeeded = true }
            let isMarketDerived = usage.visit(parsed, succeeded: succeeded)
            results.append(LineResult(
                line: line, kind: kind, tokens: Self.marking(references, in: isText ? parsed.textTokens : parsed.tokens),
                emptyReason: emptyReason, references: references, isMarketDerived: isMarketDerived,
                stocks: usage.lineTickers.map(context.stocks.lookup),
                gold: usage.lineGold.map { GoldLookup(measure: $0, quote: context.gold.quote(for: $0.type)) },
                settlement: pass.settlement, lunar: pass.lunar,
                words: pass.words, wordsUnavailable: pass.wordsUnavailable,
                isAggregate: parsed.isAggregate, isSettleUp: parsed.isSettleUp,
                salary: succeeded ? pass.salary : nil,
                rates: pass.rates.take()
            ))
            if case .value(let value) = kind { pass.lineValues.append(value) } else { pass.lineValues.append(nil) }
        }
        try Task.checkCancellation()
        return results
    }

    /// What a `total` and an `avg` line would show if these values were the only lines of a section:
    /// the same conversions, the same rules for mixing values, and the same errors.
    public static func totals(of values: [Value], context: EvaluationContext) -> Totals {
        EvaluationPass(context: context, now: context.clock.now, assignedNames: []).totals(of: values)
    }

    private static func marking(_ references: [LineReference], in tokens: [Token]) -> [Token] {
        guard !references.isEmpty else { return tokens }
        let marked = references.map { Token(kind: .reference, range: $0.range) }
        let others = tokens.filter { token in !references.contains { $0.range == token.range } }
        return (others + marked).sorted { $0.range.location < $1.range.location }
    }
}

/// The sum and the average of some lines, as `total` and `avg` work them out.
public struct Totals: Equatable, Sendable {
    /// Each is what a `total` or an `avg` line would show, or its error. The average can fail alone.
    public let sum: Result<Value, TotalsFailure>
    public let average: Result<Value, TotalsFailure>
}

/// Why a `total` or `avg` line has an error, with the message it shows.
public struct TotalsFailure: Error, Equatable, Sendable {
    public enum Reason: Equatable, Sendable {
        /// Money in two currencies met, as `5 USD` and `7 EUR`.
        case differentCurrencies
        /// Quantities that don't convert met, as `1 kg` and `1 m`.
        case incompatibleUnits
        /// Values of different kinds met, as `5` and `7 USD`, or `10%` and `100`.
        case differentKinds
        /// The sum or the average went outside the supported range.
        case outOfRange
        case noValues
    }

    public let reason: Reason
    public let message: String
}

private extension ParsedLine {
    var isSettleUp: Bool {
        if case .settleUp = kind { true } else { false }
    }

    /// Lines whose values `record` leaves out of every total.
    var isAggregate: Bool {
        switch kind {
        case .aggregate, .settleUp: true
        default: usesTagTotal
        }
    }
}

/// Leaves a line empty instead of marking it as an error.
private struct EmptyResult: Error {
    let reason: String
}

/// Demotes a parsed finance candidate with an undefined bare word to plain note text.
private struct FallbackToText: Error {}

/// A salary phrase that can't be worked out, as `lương gross 30 USD` or `vùng 5`. Its line shows the error even
/// where a failed calculation is text, with a tag, after a label or before `bằng chữ`.
private struct SalaryMistake: Error {
    let diagnostic: Diagnostic
}

/// The exchange rates looked up since they were last taken. A class, so that evaluating an expression can
/// add to it without being able to change anything else about the pass.
private final class RateLog {
    private var lookups: [RateLookup] = []

    func add(_ lookup: RateLookup) { lookups.append(lookup) }

    func take() -> [RateLookup] {
        defer { lookups = [] }
        return lookups
    }
}

private struct EvaluationPass {
    private enum ArithmeticError: Error {
        case divisionByZero
    }

    let context: EvaluationContext
    let now: Date
    private let assignedNames: Set<String>
    /// The value of every line so far, for references.
    var lineValues: [Value?] = []
    private var variables: [String: Value] = [:]
    private var previous: Value?
    private var section = Section()
    /// Tagged lines so far, by tag. Unlike `section`, these span the whole note.
    private var tagged: [String: Section] = [:]
    /// Every tagged line so far that counts toward tag totals, for settle-up lines.
    private var taggedLines: [(number: Int, tags: [String], value: Value)] = []
    /// Where each tag's lines are in `taggedLines`, in order.
    private var taggedLinesByTag: [String: [Int]] = [:]
    /// What each settle-up line in this pass worked out, by its people and the last line it counted.
    /// Lines are only ever added, so the same people and last line mean the same lines.
    private var settlements: [SettlementKey: Result<Settlement, any Error>] = [:]

    private struct SettlementKey: Hashable {
        let people: [SettleUp.Person]
        let lastLine: Int
    }
    /// What the line evaluated last settles, when it is a settle-up line.
    var settlement: Settlement?
    /// What the line evaluated last shows, when it is a lunar phrase.
    var lunar: LunarResult?
    /// The words the line evaluated last shows, when it ends in `bằng chữ`.
    var words: AmountInWords?
    /// Why that line has no words, when it has a value but no words for it.
    var wordsUnavailable: String?
    /// How the line evaluated last worked out its value, when it is a salary phrase.
    var salary: SalaryBreakdown?
    /// Whether the line evaluated last failed on a salary phrase.
    var salaryFailed = false
    /// The exchange rates looked up for the line evaluated last.
    let rates = RateLog()

    init(context: EvaluationContext, now: Date, assignedNames: Set<String>) {
        self.context = context
        self.now = now
        self.assignedNames = assignedNames
    }

    func references(of parsed: ParsedLine, on line: SourceLine) -> [LineReference] {
        guard !parsed.references.isEmpty else { return [] }
        let text = line.text as NSString
        return parsed.references.filter { reference in
            !assignedNames.contains(text.substring(with: NSRange(location: reference.range.location, length: reference.range.length)))
        }
    }

    mutating func evaluate(_ parsed: ParsedLine, on line: SourceLine) throws -> LineResult.Kind {
        let lineRange = SourceRange(location: 0, length: line.text.utf16.count)
        do {
            switch parsed.kind {
            case .blank:
                section = Section()
                return .blank
            case .comment:
                return .comment
            case .header:
                return .header
            case .error(let diagnostic):
                return .error(diagnostic)
            case .expression(let expression):
                let value = try topValue(of: expression, on: parsed)
                readInWords(value, on: parsed)
                try record(value, from: parsed)
                return .value(value)
            case .assignment(let name, let expression):
                let value = try topValue(of: expression, on: parsed)
                readInWords(value, on: parsed)
                try record(value, from: parsed)
                variables[name] = value
                return .value(value)
            case .aggregate(let aggregation):
                let value = try aggregate(aggregation, of: section)
                readInWords(value, on: parsed)
                previous = value
                return .value(value)
            case .settleUp(let settleUp, _):
                let settlement = try settle(settleUp)
                // Like a tag total, it never counts toward another total, but `prev` is one share.
                previous = settlement.share
                self.settlement = settlement
                return .value(settlement.share)
            }
        } catch is CancellationError {
            throw CancellationError()
        } catch let empty as EmptyResult {
            throw empty
        } catch is FallbackToText {
            throw FallbackToText()
        } catch let mistake as SalaryMistake {
            salaryFailed = true
            return .error(diagnostic(for: mistake.diagnostic, range: lineRange))
        } catch {
            return .error(diagnostic(for: error, range: lineRange))
        }
    }

    /// The value of a line's calculation, keeping what a salary phrase or a lunar phrase shows on hover.
    private mutating func topValue(of expression: Expression, on line: ParsedLine) throws -> Value {
        guard case .salary(let phrase) = expression.kind else { return try lunarValue(of: expression, on: line) }
        let worked = try salary(phrase)
        salary = worked.breakdown
        return worked.value
    }

    /// The value of a lunar phrase, as `còn bao nhiêu ngày đến Tết`, and what it shows.
    /// A variable, `prev` or `lineN` that is not a date leaves the line as text, as it was before lunar phrases;
    /// one that is a date outside the supported years is an error, as the same date typed is.
    private mutating func lunarValue(of expression: Expression, on line: ParsedLine) throws -> Value {
        guard let display = line.lunarDisplay else { return try evaluate(expression) }
        let value: Value
        switch expression.kind {
        case .variable, .previous:
            do {
                value = try evaluate(expression)
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                throw FallbackToText()
            }
            guard case .date = value else { throw FallbackToText() }
        default:
            value = try evaluate(expression)
        }
        let (shown, result) = try LunarResult.make(display, of: value, now: now, context: context)
        lunar = result
        return shown
    }

    /// Works out the words of a line that ends in `bằng chữ`. They are only shown: the line's value counts
    /// as it would without them, and a value without words, such as a date, shows as usual with the reason.
    private mutating func readInWords(_ value: Value, on line: ParsedLine) {
        guard line.isInWords else { return }
        do {
            words = try AmountInWords(value)
        } catch {
            wordsUnavailable = (error as? AmountInWords.Unreadable)?.reason
        }
    }

    private func evaluate(_ expression: Expression) throws -> Value {
        try Task.checkCancellation()
        do {
            return try checked(resolve(expression))
        } catch is CancellationError {
            throw CancellationError()
        } catch let empty as EmptyResult {
            throw empty
        } catch is FallbackToText {
            throw FallbackToText()
        } catch let mistake as SalaryMistake {
            throw mistake
        } catch {
            throw diagnostic(for: error, range: expression.range)
        }
    }

    private func resolve(_ expression: Expression) throws -> Value {
        switch expression.kind {
        case .number(let amount, let scale):
            switch scale {
            case .unscaled: return .number(amount)
            case .thousand: return .number(DecimalArithmetic.multiply(amount, 1_000))
            case .million: return .number(DecimalArithmetic.multiply(amount, 1_000_000))
            case .billion: return .number(DecimalArithmetic.multiply(amount, 1_000_000_000))
            }
        case .variable(let name):
            if let value = variables[name] { return value }
            guard !assignedNames.contains(name), let target = LineReference.target(of: name) else {
                throw Diagnostic(message: "Unknown variable \(name)")
            }
            guard target > 0, target <= lineValues.count, let value = lineValues[target - 1] else {
                throw EmptyResult(reason: LineReference(target: target, range: expression.range).emptyReason(on: lineValues.count + 1))
            }
            return value
        case .previous:
            guard let previous else { throw Diagnostic(message: "No previous value") }
            return previous
        case .unary(let operation, let operand):
            let value = try evaluate(operand)
            return try scale(value) { operation == .minus ? -$0 : $0 }
        case .binary(let operation, let left, let right):
            return try combine(operation, evaluate(left), evaluate(right))
        case .percentage(let operand):
            return try .percentage(DecimalArithmetic.divide(number(evaluate(operand)), 100))
        case .percentOf(let percent, let base):
            let ratio = try fraction(evaluate(percent))
            return try scale(evaluate(base)) { DecimalArithmetic.multiply($0, ratio) }
        case .percentChange(let base, let percent, let direction):
            let ratio = try fraction(evaluate(percent))
            let factor = direction == .increase ? 1 + ratio : 1 - ratio
            return try scale(evaluate(base)) { DecimalArithmetic.multiply($0, factor) }
        case .percentRatio(let part, let whole):
            let numerator = try evaluate(part)
            let denominator = try evaluate(whole)
            do {
                return try .percentage(number(combine(.divide, numerator, denominator)))
            } catch ArithmeticError.divisionByZero {
                throw Diagnostic(message: "Division by zero", range: whole.range)
            }
        case .quantity(let operand, let symbol):
            let amount = try number(evaluate(operand))
            guard let unit = context.units.unit(for: symbol) else {
                throw Diagnostic(message: "Unknown unit \(symbol)")
            }
            return .quantity(amount, unit: unit)
        case .money(let operand, let code):
            return try .money(number(evaluate(operand)), currencyCode: currencyCode(code))
        case .stock(let ticker):
            guard let quote = context.stocks.lookup(ticker).quote else { throw Diagnostic(message: "No price for \(ticker)") }
            return .money(quote.price, currencyCode: quote.currencyCode)
        case .gold(let measure):
            return try gold(measure)
        case .date(let expression):
            return try .date(context.dates.resolve(expression, now: now, timeZones: context.timeZones))
        case .conversion(let operand, let target):
            if let coin = CoinCatalog.bareCoin(operand, convertedTo: target), variables[coin] == nil {
                return try convert(.money(1, currencyCode: coin), to: target)
            }
            return try convert(evaluate(operand), to: target)
        case .tagTotal(let aggregation, let tag):
            guard let lines = tagged[tag] else { throw EmptyResult(reason: "No lines above are tagged #\(tag).") }
            return try aggregate(aggregation, of: lines)
        case .salary(let phrase):
            return try salary(phrase).value
        case .finance(let operation, let principalExpr, let rateExpr, let termExpr, let termUnit, let compoundingPeriod):
            return try evaluateFinance(
                operation,
                principal: principalExpr,
                annualRate: rateExpr,
                term: termExpr,
                termUnit: termUnit,
                compoundingPeriod: compoundingPeriod,
                range: expression.range
            )
        }
    }

    /// A salary phrase worked out, with its amount evaluated once: the breakdown, and the value in dong, of the
    /// same kind as the amount (money for `30tr`, a number for `30000000`).
    private func salary(_ phrase: SalaryPhrase) throws -> (breakdown: SalaryBreakdown, value: Value) {
        // As in finance phrases, a word that holds nothing makes the line a note, not an error.
        if case .variable(let name) = phrase.amount.kind, variables[name] == nil, !assignedNames.contains(name),
           LineReference.target(of: name) == nil {
            throw FallbackToText()
        }
        if let mistake = phrase.mistake { throw SalaryMistake(diagnostic: mistake) }
        // An amount that fails inside the phrase, as `(1 / 0)` or `prev` on the first line, is a salary mistake too.
        let given: Value
        do {
            given = try evaluate(phrase.amount)
        } catch is CancellationError {
            throw CancellationError()
        } catch let empty as EmptyResult {
            throw empty
        } catch is FallbackToText {
            throw FallbackToText()
        } catch let mistake as SalaryMistake {
            throw mistake
        } catch {
            throw SalaryMistake(diagnostic: diagnostic(for: error, range: phrase.amount.range))
        }
        let amount: Decimal
        switch given {
        case .number(let value), .money(let value, "VND"):
            amount = value
        default:
            throw SalaryMistake(diagnostic: Diagnostic(message: "A salary is an amount in dong", range: phrase.amount.range))
        }
        guard amount >= 0 else {
            throw SalaryMistake(diagnostic: Diagnostic(message: "A salary can't be negative", range: phrase.amount.range))
        }
        let breakdown = SalaryBreakdown(direction: phrase.direction, amount: amount, dependants: phrase.dependants,
                                        region: phrase.region, law: .inForce(on: now))
        return (breakdown, given.withAmount(breakdown.result))
    }

    private func evaluateFinance(
        _ operation: FinanceOperation,
        principal principalExpr: Expression,
        annualRate rateExpr: Expression,
        term termExpr: Expression,
        termUnit: FinanceTermUnit,
        compoundingPeriod: FinanceCompoundingPeriod?,
        range: SourceRange
    ) throws -> Value {
        if case .variable(let name) = principalExpr.kind,
           variables[name] == nil,
           !assignedNames.contains(name),
           LineReference.target(of: name) == nil {
            throw FallbackToText()
        }

        let principalValue = try evaluate(principalExpr)
        let principalAmount: Decimal
        let currencyCode: String?
        switch principalValue {
        case .number(let amount):
            principalAmount = amount
            currencyCode = nil
        case .money(let amount, let code):
            principalAmount = amount
            currencyCode = code
        default:
            throw Diagnostic(message: "Principal must be a number or money amount", range: principalExpr.range)
        }

        let rateValue = try evaluate(rateExpr)
        guard case .percentage(let annualRate) = rateValue else {
            throw Diagnostic(message: "Expected a percentage for the interest rate", range: rateExpr.range)
        }

        let termValue = try evaluate(termExpr)
        guard case .number(let termAmount) = termValue else {
            throw Diagnostic(message: "Expected a number for the term", range: termExpr.range)
        }
        let months = try FinanceCalculator.wholeMonths(from: termAmount, unit: termUnit, range: termExpr.range)

        let compoundingPeriodMonths: Int?
        if let compoundingPeriod {
            let periodValue = try evaluate(compoundingPeriod.amount)
            guard case .number(let periodAmount) = periodValue else {
                throw Diagnostic(message: "Expected a number for the compounding period", range: compoundingPeriod.amount.range)
            }
            let periodMonths = try FinanceCalculator.wholeMonths(
                from: periodAmount,
                unit: compoundingPeriod.unit,
                range: compoundingPeriod.amount.range,
                subject: "Compounding period"
            )
            guard months.isMultiple(of: periodMonths) else {
                throw FallbackToText()
            }
            compoundingPeriodMonths = periodMonths
        } else {
            compoundingPeriodMonths = nil
        }

        let computed: Decimal
        switch operation {
        case .monthlyLoanPayment:
            computed = try FinanceCalculator.monthlyLoanPayment(
                principal: principalAmount,
                annualRate: annualRate,
                months: months,
                principalRange: principalExpr.range,
                rateRange: rateExpr.range,
                expressionRange: range
            )
        case .simpleInterest:
            computed = try FinanceCalculator.simpleInterest(
                principal: principalAmount,
                annualRate: annualRate,
                months: months,
                principalRange: principalExpr.range,
                rateRange: rateExpr.range,
                expressionRange: range
            )
        case .savingsBalance:
            computed = try FinanceCalculator.savingsBalance(
                principal: principalAmount,
                annualRate: annualRate,
                months: months,
                compoundingPeriodMonths: compoundingPeriodMonths,
                principalRange: principalExpr.range,
                rateRange: rateExpr.range,
                expressionRange: range
            )
        case .compoundInterest:
            computed = try FinanceCalculator.compoundInterest(
                principal: principalAmount,
                annualRate: annualRate,
                months: months,
                compoundingPeriodMonths: compoundingPeriodMonths,
                principalRange: principalExpr.range,
                rateRange: rateExpr.range,
                expressionRange: range
            )
        case .regularMonthlySaving:
            computed = try FinanceCalculator.regularMonthlySaving(
                monthlyDeposit: principalAmount,
                annualRate: annualRate,
                months: months,
                principalRange: principalExpr.range,
                rateRange: rateExpr.range,
                expressionRange: range
            )
        case .totalLoanInterest:
            computed = try FinanceCalculator.totalLoanInterest(
                principal: principalAmount,
                annualRate: annualRate,
                months: months,
                principalRange: principalExpr.range,
                rateRange: rateExpr.range,
                expressionRange: range
            )
        case .totalLoanRepayment:
            computed = try FinanceCalculator.totalLoanRepayment(
                principal: principalAmount,
                annualRate: annualRate,
                months: months,
                principalRange: principalExpr.range,
                rateRange: rateExpr.range,
                expressionRange: range
            )
        }
        return currencyCode.map { .money(computed, currencyCode: $0) } ?? .number(computed)
    }

    private func combine(_ operation: BinaryOperator, _ left: Value, _ right: Value) throws -> Value {
        switch (left, right) {
        case (.number(let lhs), .number(let rhs)):
            return try .number(calculate(operation, lhs, rhs))
        case (.percentage(let lhs), .percentage(let rhs)):
            switch operation {
            case .add, .subtract:
                return try .percentage(calculate(operation, lhs, rhs))
            case .multiply, .divide:
                return try .number(calculate(operation, lhs, rhs))
            default:
                break
            }
        case (.quantity(let lhs, let unit), .quantity(let rhs, let other)) where unit.dimension == other.dimension:
            switch operation {
            case .add, .subtract, .divide:
                let converted = unit == other ? rhs : try context.units.convert(rhs, from: other, to: unit)
                let amount = try calculate(operation, lhs, converted)
                return operation == .divide ? .number(amount) : .quantity(amount, unit: unit)
            default:
                break
            }
        case (.money(let lhs, let code), .money(let rhs, let other)) where code == other:
            switch operation {
            case .add, .subtract, .divide:
                let amount = try calculate(operation, lhs, rhs)
                return operation == .divide ? .number(amount) : .money(amount, currencyCode: code)
            default:
                break
            }
        case (.date(let date), .quantity(let amount, let unit)) where unit.dimension == .time:
            switch operation {
            case .add: return try .date(context.dates.adding(amount, unit: unit, to: date, units: context.units))
            case .subtract: return try .date(context.dates.adding(-amount, unit: unit, to: date, units: context.units))
            default: break
            }
        case (.quantity(let amount, let unit), .date(let date)) where unit.dimension == .time && operation == .add:
            return try .date(context.dates.adding(amount, unit: unit, to: date, units: context.units))
        case (.date(let end), .date(let start)) where operation == .subtract:
            guard let seconds = context.units.unit(for: "s"), seconds.dimension == .time else {
                throw Diagnostic(message: "Seconds are unavailable")
            }
            return .quantity(context.dates.seconds(from: start, to: end), unit: seconds)
        case (.number(let amount), .percentage(let ratio)) where operation == .divide:
            return try .number(calculate(.divide, amount, ratio))
        case (.number(let amount), _) where operation == .multiply:
            if case .percentage(let ratio) = right { return .number(DecimalArithmetic.multiply(amount, ratio)) }
            return try scale(right) { DecimalArithmetic.multiply($0, amount) }
        case (_, .number(let amount)) where operation == .multiply || operation == .divide:
            if operation == .multiply, case .percentage(let ratio) = left { return .number(DecimalArithmetic.multiply(ratio, amount)) }
            return try scale(left) { try calculate(operation, $0, amount) }
        default:
            break
        }
        throw Diagnostic(message: "Incompatible values for this operation")
    }

    private func calculate(_ operation: BinaryOperator, _ lhs: Decimal, _ rhs: Decimal) throws -> Decimal {
        switch operation {
        case .add: return lhs + rhs
        case .subtract: return lhs - rhs
        case .multiply: return DecimalArithmetic.multiply(lhs, rhs)
        case .divide:
            guard rhs != 0 else { throw ArithmeticError.divisionByZero }
            return DecimalArithmetic.divide(lhs, rhs)
        case .power:
            return try power(lhs, rhs)
        case .modulo:
            guard rhs != 0 else { throw Diagnostic(message: "Modulo by zero") }
            return DecimalArithmetic.remainder(lhs, rhs)
        }
    }

    private func power(_ base: Decimal, _ exponent: Decimal) throws -> Decimal {
        if exponent == 0 || base == 1 { return 1 }
        if base == 0 {
            guard exponent > 0 else { throw Diagnostic(message: "Division by zero") }
            return 0
        }

        if let integer = Int(NSDecimalNumber(decimal: exponent).stringValue) {
            var remaining = integer.magnitude
            var factor = integer < 0 ? DecimalArithmetic.divide(1, base) : base
            var result = Decimal(1)
            while remaining != 0 {
                if remaining.isMultiple(of: 2) == false { result = DecimalArithmetic.multiply(result, factor) }
                remaining /= 2
                if remaining != 0 { factor = DecimalArithmetic.multiply(factor, factor) }
            }
            return result
        }

        let result = Foundation.pow(
            NSDecimalNumber(decimal: base).doubleValue,
            NSDecimalNumber(decimal: exponent).doubleValue
        )
        guard result.isFinite, let value = Decimal(string: String(result), locale: Locale(identifier: "en_US_POSIX")) else {
            throw Diagnostic(message: "Power is undefined or outside the supported numeric range")
        }
        return value
    }

    /// The price of one weight of gold, in dong.
    private func gold(_ measure: GoldMeasure) throws -> Value {
        guard let quote = context.gold.quote(for: measure.type) else {
            throw Diagnostic(message: "No price for \(measure.type.name)")
        }
        return .money(DecimalArithmetic.multiply(quote.price(measure.side), measure.weight.perLuong), currencyCode: "VND")
    }

    private func convert(_ value: Value, to target: ConversionTarget) throws -> Value {
        if case .gold(let measure, let word) = target {
            // A plain number is an amount of dong, as in `50tr sang chỉ vàng`.
            let dong: Decimal
            switch value {
            case .number(let amount): dong = amount
            case .money: dong = try convert(value, to: .currency("VND")).amount
            default:
                // A date or a weight is no amount of gold, so the line reads as it would without gold.
                guard let word else { throw FallbackToText() }
                return try convert(value, to: .symbol(word))
            }
            guard case .money(let price, _) = try gold(measure), price > 0 else { throw Diagnostic(message: "No price for gold") }
            return .quantity(DecimalArithmetic.divide(dong, price), unit: measure.weight.unit)
        }
        switch (value, target) {
        case (.quantity(let amount, let source), .unit(let symbol)),
             (.quantity(let amount, let source), .symbol(let symbol)):
            guard let destination = context.units.unit(for: symbol) else {
                throw Diagnostic(message: "Unknown unit \(symbol)")
            }
            return try .quantity(context.units.convert(amount, from: source, to: destination), unit: destination)
        case (.money(let amount, let source), .currency(let code)),
             (.money(let amount, let source), .symbol(let code)):
            let destination = try currencyCode(code)
            if source == destination { return value }
            var rate = context.exchangeRates.rate(from: source, to: destination)
            if let multiplier = rate?.multiplier, multiplier.isNaN || multiplier <= 0 { rate = nil }
            rates.add(RateLookup(source: source, destination: destination, rate: rate))
            guard let rate else {
                for coin in [source, destination].compactMap(CoinCatalog.coin(for:))
                where context.exchangeRates.rate(from: coin.symbol, to: "USD") == nil {
                    throw EmptyResult(reason: coin.missingPriceReason)
                }
                throw Diagnostic(message: "No exchange rate from \(source) to \(destination)")
            }
            return .money(DecimalArithmetic.multiply(amount, rate.multiplier), currencyCode: destination)
        case (.date(let date), .timeZone(let identifier)),
             (.date(let date), .symbol(let identifier)):
            guard let zone = context.timeZones.timeZone(for: identifier) else {
                throw Diagnostic(message: "Unknown time zone \(identifier)")
            }
            return .date(ZonedDate(instant: date.instant, timeZone: zone))
        default:
            throw Diagnostic(message: "Incompatible conversion")
        }
    }

    private func currencyCode(_ code: String) throws -> String {
        if CoinCatalog.isCoin(code) {
            // The user's own variable hides the coin, unless it holds an amount of that coin.
            if let variable = variables[code] {
                guard case .money(_, code) = variable else { throw Diagnostic(message: "\(code) is a variable") }
            }
            return code
        }
        let normalized = code.uppercased()
        guard Self.currencyCodes.contains(normalized) else {
            throw Diagnostic(message: "Unknown currency \(code)")
        }
        return normalized
    }

    private static let currencyCodes = Set(Locale.Currency.isoCurrencies.map(\.identifier))

    private func number(_ value: Value) throws -> Decimal {
        guard case .number(let amount) = value else { throw Diagnostic(message: "Expected a number") }
        return amount
    }

    private func fraction(_ value: Value) throws -> Decimal {
        guard case .percentage(let amount) = value else { throw Diagnostic(message: "Expected a percentage") }
        return amount
    }

    private func scale(_ value: Value, _ transform: (Decimal) throws -> Decimal) throws -> Value {
        switch value {
        case .number(let amount): return try .number(transform(amount))
        case .percentage(let fraction): return try .percentage(transform(fraction))
        case .quantity(let amount, let unit): return try .quantity(transform(amount), unit: unit)
        case .money(let amount, let code): return try .money(transform(amount), currencyCode: code)
        case .date: throw Diagnostic(message: "A date cannot be scaled")
        }
    }

    private func checked(_ value: Value) throws -> Value {
        let valid: Bool
        switch value {
        case .number(let amount), .percentage(let amount), .quantity(let amount, _), .money(let amount, _):
            valid = !amount.isNaN
        case .date(let date):
            valid = date.instant.timeIntervalSinceReferenceDate.isFinite
        }
        guard valid else { throw Diagnostic(message: "Result is outside the supported range") }
        return value
    }

    private func diagnostic(for error: any Error, range: SourceRange) -> Diagnostic {
        if let diagnostic = error as? Diagnostic {
            return Diagnostic(message: diagnostic.message, range: diagnostic.range ?? range)
        }
        if case ArithmeticError.divisionByZero = error {
            return Diagnostic(message: "Division by zero", range: range)
        }
        return Diagnostic(message: error.localizedDescription, range: range)
    }

    private struct Section {
        var sum: Value?
        var count = 0
        var failure: String?
        /// Why the line that set `failure` couldn't be added.
        var failureReason: TotalsFailure.Reason?
    }

    private mutating func record(_ value: Value, from line: ParsedLine) throws {
        // Aggregate results never enter a running total, even though they can update prev.
        if !line.usesTagTotal {
            section = try adding(value, to: section)
            for tag in line.tags { tagged[tag] = try adding(value, to: tagged[tag] ?? Section()) }
            if !line.tags.isEmpty {
                for tag in line.tags { taggedLinesByTag[tag, default: []].append(taggedLines.count) }
                taggedLines.append((lineValues.count + 1, line.tags, value))
            }
        }
        previous = value
    }

    private func adding(_ value: Value, to section: Section) throws -> Section {
        guard section.failure == nil else { return section }
        var section = section
        do {
            if let sum = section.sum {
                section.sum = try checked(combine(.add, sum, value))
            } else {
                section.sum = try scale(value) { $0 }
            }
            section.count += 1
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            section.failure = diagnostic(for: error, range: .init(location: 0, length: 0)).message
            section.failureReason = Self.reason(adding: value, to: section.sum)
        }
        return section
    }

    /// Why `value` couldn't be added to `sum`: the two values the addition stopped at.
    private static func reason(adding value: Value, to sum: Value?) -> TotalsFailure.Reason {
        switch (sum, value) {
        case (.money(_, let code)?, .money(_, let other)) where code != other: .differentCurrencies
        case (.quantity(_, let unit)?, .quantity(_, let other)) where unit.dimension != other.dimension: .incompatibleUnits
        case (.number?, .number), (.percentage?, .percentage), (.money?, .money), (.quantity?, .quantity), (nil, _): .outOfRange
        default: .differentKinds
        }
    }

    /// Splits every tagged line above that names one of the people equally among them. Settle-up lines
    /// with the same people and the same lines share the work.
    private mutating func settle(_ settleUp: SettleUp) throws -> Settlement {
        let people = settleUp.people
        let found = people.map { taggedLinesByTag[$0.tag] ?? [] }
        guard let lastLine = found.compactMap(\.last).max() else {
            throw EmptyResult(reason: "No lines above are tagged \(Self.list(people.map { "#\($0.name)" }, joinedBy: "or")).")
        }
        let key = SettlementKey(people: people, lastLine: lastLine)
        if let settled = settlements[key] { return try settled.get() }
        let lines = Set(found.joined()).sorted().map { taggedLines[$0] }
        let settled = Result { try settle(people, lines: lines) }
        settlements[key] = settled
        return try settled.get()
    }

    private func settle(_ people: [SettleUp.Person], lines: [(number: Int, tags: [String], value: Value)]) throws -> Settlement {
        let position = Dictionary(people.enumerated().map { ($1.tag, $0) }, uniquingKeysWith: { first, _ in first })
        func listed(_ tags: [String]) -> [Int] { tags.compactMap { position[$0] } }
        if let line = lines.first(where: { listed($0.tags).count > 1 }) {
            let names = Self.list(listed(line.tags).sorted().map { "#\(people[$0].name)" }, joinedBy: "and")
            throw EmptyResult(reason: "Line \(line.number) is tagged \(names), so it isn't clear who paid. "
                              + "Keep one of these tags on that line to split the costs.")
        }
        // The same rules as a total: each line is added in the unit of the first one, converted on its own,
        // mixed currencies don't add up, and a sum that goes out of range on the way is an error even if
        // later lines bring it back.
        let zero = lines[0].value.withAmount(0)
        var paid = [Decimal](repeating: 0, count: people.count)
        var running = Decimal(0)
        for line in lines {
            let amount: Decimal
            do {
                amount = try checked(combine(.add, zero, line.value)).amount
            } catch {
                throw Diagnostic(message: "Cannot split these lines: \(diagnostic(for: error, range: .init(location: 0, length: 0)).message)")
            }
            let person = listed(line.tags)[0]
            running += amount
            paid[person] += amount
            guard !running.isNaN, !paid[person].isNaN else { throw Diagnostic(message: "Result is outside the supported range") }
        }
        // The finest step the results formatter rounds balances of one or more to.
        let stepDigits = switch zero {
        case .money(_, let code) where CoinCatalog.isCoin(code): TallyFormatter.coinFractionDigits
        case .percentage: TallyFormatter.numberFractionDigits + 2
        default: max(TallyFormatter.numberFractionDigits, TallyFormatter.moneyFractionDigits)
        }
        guard let settlement = Settlement.evenSplit(names: people.map(\.name), paid: paid, lineCount: lines.count,
                                                    template: zero, stepDigits: stepDigits)
        else { throw Diagnostic(message: "Result is outside the supported range") }
        return settlement
    }

    private static func list(_ items: [String], joinedBy word: String) -> String {
        guard items.count > 1 else { return items.first ?? "" }
        return items.dropLast().joined(separator: ", ") + " \(word) " + items[items.count - 1]
    }

    /// A section of only these values, then its `total` and `avg`.
    func totals(of values: [Value]) -> Totals {
        var section = Section()
        // Only cancellation throws here, and nothing cancels this.
        for value in values { section = (try? adding(value, to: section)) ?? section }
        func result(_ aggregation: Aggregation) -> Result<Value, TotalsFailure> {
            do {
                return .success(try aggregate(aggregation, of: section))
            } catch {
                let message = diagnostic(for: error, range: .init(location: 0, length: 0)).message
                let reason = section.failureReason ?? (section.sum == nil ? .noValues : .outOfRange)
                return .failure(TotalsFailure(reason: reason, message: message))
            }
        }
        return Totals(sum: result(.total), average: result(.average))
    }

    private func aggregate(_ aggregation: Aggregation, of section: Section) throws -> Value {
        if let failure = section.failure { throw Diagnostic(message: "Cannot aggregate this section: \(failure)") }
        guard let sum = section.sum else { throw Diagnostic(message: "No values in this section") }
        if aggregation == .average {
            return try checked(scale(sum) { DecimalArithmetic.divide($0, Decimal(section.count)) })
        }
        return sum
    }
}

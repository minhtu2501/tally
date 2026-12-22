import Foundation

/// Who owes how much after a group shares its costs, and the transfers that settle it.
/// Every amount has the type and unit of `total` and full precision; only display rounds.
public struct Settlement: Equatable, Sendable {
    public struct Person: Equatable, Sendable {
        /// As the settle-up line writes the tag, without `#`.
        public let name: String
        public let paid: Value
        /// What they paid minus their share: positive when they get money back.
        public let balance: Value
    }

    public struct Transfer: Equatable, Sendable {
        public let from: String
        public let to: String
        public let amount: Value
    }

    public let total: Value
    /// One person's share. The line's value, for `prev`, `lineN` and variables.
    public let share: Value
    /// In the order the settle-up line lists them.
    public let people: [Person]
    /// How many lines above were counted.
    public let lineCount: Int
    /// `count × balance` for each person: exact, so groups that settle among themselves are found exactly.
    private let scaledBalances: [Decimal]

    /// The fewest transfers that settle the exact balances, at full precision: largest first, equal amounts
    /// in the order the payers, then the receivers, are listed. What the line shows is `plan(formatter:…)`.
    public var transfers: [Transfer] {
        let count = Decimal(people.count)
        return Self.transfers(balances: scaledBalances).map { transfer in
            Transfer(from: people[transfer.from].name, to: people[transfer.to].name,
                     amount: total.withAmount(DecimalArithmetic.divide(transfer.amount, count)))
        }
    }

    /// Splits what each person paid equally among them. `paid` holds one amount per person, all in one
    /// type and unit; `template` is any value of that type and unit, used to rebuild amounts. `stepDigits` is
    /// the most decimals the line may round balances to. Nil when an amount is outside the range `Decimal`
    /// can hold, or too large for steps of `stepDigits` decimals to be carried exactly beside it.
    static func evenSplit(names: [String], paid: [Decimal], lineCount: Int, template: Value, stepDigits: Int) -> Settlement? {
        let count = Decimal(names.count)
        let total = paid.reduce(0, +)
        let scaled = paid.map { DecimalArithmetic.multiply($0, count) - total }
        let balances = scaled.map { DecimalArithmetic.divide($0, count) }
        let share = DecimalArithmetic.divide(total, count)
        guard !([total, share] + scaled + balances).contains(where: \.isNaN) else { return nil }
        // Rounding works on `count ×` the amounts, to the step: those digits must all fit, with room to spare.
        let largest = DecimalArithmetic.multiply(([total] + paid).map(\.magnitude).max() ?? 0, count)
        guard integerDigits(largest) + stepDigits <= carriedDigits else { return nil }
        func value(_ amount: Decimal) -> Value { template.withAmount(amount) }
        let people = names.indices.map { Person(name: names[$0], paid: value(paid[$0]), balance: value(balances[$0])) }
        let settlement = Settlement(total: value(total), share: value(share), people: people, lineCount: lineCount, scaledBalances: scaled)
        // Carried exactly, balances rounded to the step add up to zero.
        guard settlement.roundedBalances(digits: stepDigits).reduce(0, +) == 0 else { return nil }
        return settlement
    }

    /// The significant digits `Decimal` carries, 38, less two to spare.
    static let carriedDigits = 36

    /// How many digits `amount` has before the decimal point, up to one more than `carriedDigits`.
    private static func integerDigits(_ amount: Decimal) -> Int {
        guard !amount.isNaN else { return carriedDigits + 1 }
        var digits = 0
        var power = Decimal(1)
        while digits <= carriedDigits, power <= amount.magnitude {
            digits += 1
            power *= 10
        }
        return digits
    }

    /// Settles balances that add up to zero with the fewest transfers: one fewer than the people in
    /// each group whose balances cancel out, found exactly for up to `exactLimit` people who owe or
    /// are owed something. Within a group, whoever owes most pays whoever is owed most. The result is
    /// largest first; equal amounts in the order the payers, then the receivers, are listed.
    static func transfers<Amount: SignedNumeric & Comparable>(balances: [Amount]) -> [(from: Int, to: Int, amount: Amount)] {
        let open = balances.indices.filter { balances[$0] != 0 }
        var result: [(from: Int, to: Int, amount: Amount)] = []
        for group in zeroSumGroups(open, balances: balances) {
            var remaining = Dictionary(uniqueKeysWithValues: group.map { ($0, balances[$0]) })
            while true {
                // The largest debt and the largest credit; on a tie, whoever is listed first.
                let debtor = remaining.filter { $0.value < 0 }.min { ($0.value, $0.key) < ($1.value, $1.key) }
                let creditor = remaining.filter { $0.value > 0 }.min { (-$0.value, $0.key) < (-$1.value, $1.key) }
                guard let debtor, let creditor else { break }
                let amount = min(-debtor.value, creditor.value)
                result.append((debtor.key, creditor.key, amount))
                remaining[debtor.key] = debtor.value + amount
                remaining[creditor.key] = creditor.value - amount
            }
        }
        return result.sorted { ($1.amount, $0.from, $0.to) < ($0.amount, $1.from, $1.to) }
    }

    static let exactLimit = 16

    /// Splits people into the most groups whose balances each add up to zero.
    private static func zeroSumGroups<Amount: SignedNumeric & Comparable>(_ people: [Int], balances: [Amount]) -> [[Int]] {
        let count = people.count
        guard count > 1, count <= exactLimit else { return people.isEmpty ? [] : [people] }
        let full = (1 << count) - 1
        var sums = [Amount](repeating: 0, count: full + 1)
        for mask in 1...full {
            let lowest = mask.trailingZeroBitCount
            sums[mask] = sums[mask & (mask - 1)] + balances[people[lowest]]
        }
        // best[mask]: the most zero-sum groups the people in `mask` can be split into, removing them one by one.
        var best = [Int](repeating: 0, count: full + 1)
        for mask in 1...full {
            var most = 0
            var rest = mask
            while rest != 0 {
                let bit = rest & -rest
                most = max(most, best[mask ^ bit])
                rest ^= bit
            }
            best[mask] = most + (sums[mask] == 0 ? 1 : 0)
        }
        var groups: [[Int]] = []
        var current: [Int] = []
        var mask = full
        while mask != 0 {
            let target = best[mask] - (sums[mask] == 0 ? 1 : 0)
            var bit = 1
            while mask & bit == 0 || best[mask ^ bit] != target { bit <<= 1 }
            current.append(people[bit.trailingZeroBitCount])
            mask ^= bit
            if sums[mask] == 0 {
                groups.append(current.sorted())
                current = []
            }
        }
        return groups
    }
}

/// The transfers a settle-up line shows, worked out on balances rounded to the precision the note shows.
public struct SettlementPlan: Equatable, Sendable {
    /// Largest first; equal amounts in the order the payers, then the receivers, are listed.
    public let transfers: [Settlement.Transfer]
    /// Each person's balance as the transfers settle it, in the order the line lists them.
    public let balances: [Value]
    /// The step the balances were rounded to, or nil when they weren't rounded.
    public let unit: Value?
}

public extension Settlement {
    /// `lan→an 166.666,67 · minh→an 46.666,67`, or `settled` when there is nothing to transfer.
    func summary(formatter: any ValueFormatting, locale: Locale, isMarketDerived: Bool = false) -> String {
        summaryParts(formatter: formatter, locale: locale, isMarketDerived: isMarketDerived).joined(separator: Self.separator)
    }

    /// The summary's transfers one by one, for layouts that can put them on separate rows.
    func summaryParts(formatter: any ValueFormatting, locale: Locale, isMarketDerived: Bool = false) -> [String] {
        // No spaces around the arrow, so two transfers fit the results column at its default width.
        let shown = shownTransfers(formatter: formatter, locale: locale, isMarketDerived: isMarketDerived).map { transfer in
            "\(transfer.from)→\(transfer.to) \(formatter.format(transfer.amount, locale: locale, isMarketDerived: isMarketDerived))"
        }
        return shown.isEmpty ? ["settled"] : shown
    }

    /// Between transfers in the summary.
    static let separator = " · "

    /// The transfers the line shows.
    func shownTransfers(formatter: any ValueFormatting, locale: Locale, isMarketDerived: Bool = false) -> [Transfer] {
        plan(formatter: formatter, locale: locale, isMarketDerived: isMarketDerived).transfers
    }

    /// Rounds the balances, not the transfers, to one step for the whole line: the coarsest precision the
    /// formatter prints any balance with, so the amounts look like the note's other results. Each balance goes
    /// down or up a step so that they still add up to zero, and the fewest transfers settle those. Each person's
    /// transfers then add up exactly to their rounded balance, which is within one step of the exact one. The
    /// people whose balances were rounded down furthest go up first; on a tie, those who are owed money, then
    /// whoever is listed first. If the formatter would print a rounded amount with fewer digits than the step,
    /// as when a balance rounds up to a size that prints fewer decimals, the step gets coarser and the plan is
    /// worked out again, so every amount prints as exactly what it is.
    func plan(formatter: any ValueFormatting, locale: Locale, isMarketDerived: Bool = false) -> SettlementPlan {
        func digits(_ amount: Decimal) -> Int? { formatter.fractionDigits(for: total.withAmount(amount), isMarketDerived: isMarketDerived) }
        let open = people.map(\.balance.amount).filter { $0 != 0 }.map(digits)
        guard !open.isEmpty, !open.contains(nil), var step = open.compactMap({ $0 }).min() else {
            // A formatter that can't say how it rounds gets the exact transfers, without those that show as zero.
            let shown = transfers.filter { transfer in
                !isZero(formatter.format(transfer.amount, locale: locale, isMarketDerived: isMarketDerived),
                        formatter: formatter, locale: locale, isMarketDerived: isMarketDerived)
            }
            return SettlementPlan(transfers: shown, balances: people.map(\.balance), unit: nil)
        }
        while true {
            let (balances, found) = rounded(to: step)
            // Digits too fine to carry beside large amounts don't add up; the line's value was checked to add up
            // at the finest step the stock formatter uses for them, so a coarser step does.
            if balances.reduce(0, +) != 0, step > 0 {
                step -= 1
                continue
            }
            // Printing an amount with fewer digits than it has would break the sums: step back to those digits.
            let printed = (balances + found.map(\.amount)).filter { $0 != 0 }
            let coarser = printed.compactMap { amount -> Int? in
                guard let shown = digits(amount), shown < step, Self.rounded(amount, shown, .plain) != amount else { return nil }
                return shown
            }.min()
            if let coarser {
                step = coarser
                continue
            }
            let shown = found.map { Transfer(from: people[$0.from].name, to: people[$0.to].name, amount: total.withAmount($0.amount)) }
            return SettlementPlan(transfers: shown, balances: balances.map { total.withAmount($0) },
                                  unit: total.withAmount(Decimal(sign: .plus, exponent: -step, significand: 1)))
        }
    }

    /// Each balance rounded down or up to `digits` decimals so that they add up to zero, when they are carried
    /// exactly. The balances rounded down furthest go up; on a tie, those who are owed, then the listed order.
    private func roundedBalances(digits: Int) -> [Decimal] {
        let unit = Decimal(sign: .plus, exponent: -digits, significand: 1)
        let exact = people.map(\.balance.amount)
        let floors = exact.map { Self.rounded($0, digits, .down) }
        let missing = DecimalArithmetic.divide(-floors.reduce(0, +), unit)
        let steps = max(0, min(people.count, Int(truncating: NSDecimalNumber(decimal: Self.rounded(missing, 0, .plain)))))
        // How far each balance was rounded down, times the number of people, which is exact.
        let count = Decimal(people.count)
        let below = people.indices.map { scaledBalances[$0] - DecimalArithmetic.multiply(floors[$0], count) }
        let owed = people.indices.map { exact[$0] > 0 ? 0 : 1 }
        let raised = Set(people.indices.sorted { (below[$1], owed[$0], $0) < (below[$0], owed[$1], $1) }.prefix(steps))
        return people.indices.map { floors[$0] + (raised.contains($0) ? unit : 0) }
    }

    /// The balances rounded to `digits` decimals so that they add up to zero, and the fewest transfers between them.
    private func rounded(to digits: Int) -> (balances: [Decimal], transfers: [(from: Int, to: Int, amount: Decimal)]) {
        let unit = Decimal(sign: .plus, exponent: -digits, significand: 1)
        let balances = roundedBalances(digits: digits)

        // Whole steps, as integers when they fit, so the search for groups is quick.
        let wholeSteps = balances.map { DecimalArithmetic.divide($0, unit) }
        let limit = Decimal(Int64(1) << 52)
        if wholeSteps.allSatisfy({ !$0.isNaN && $0.magnitude < limit }) {
            let found = Self.transfers(balances: wholeSteps.map { Int(truncating: NSDecimalNumber(decimal: $0)) })
                .map { ($0.from, $0.to, DecimalArithmetic.multiply(Decimal($0.amount), unit)) }
            return (balances, found)
        }
        return (balances, Self.transfers(balances: balances))
    }

    /// The total, the share, and what each person paid and owes as the line settles it, for the hover.
    func explanation(formatter: any ValueFormatting, locale: Locale, isMarketDerived: Bool = false) -> String {
        func format(_ value: Value) -> String { formatter.format(value, locale: locale, isMarketDerived: isMarketDerived) }
        let plan = plan(formatter: formatter, locale: locale, isMarketDerived: isMarketDerived)
        let lines = lineCount == 1 ? "1 line" : "\(lineCount) lines"
        var text = ["Split evenly between \(people.count) people: \(format(total)) from \(lines) above, \(format(share)) each."]
        var isRounded = false
        for (person, planned) in zip(people, plan.balances) {
            let balance = format(planned.withAmount(abs(planned.amount)))
            // From the amounts, not the printed text: a balance that rounds away says so even if it would print as zero.
            if planned.amount != person.balance.amount { isRounded = true }
            let outcome = if planned.amount == 0 || isZero(balance, formatter: formatter, locale: locale, isMarketDerived: isMarketDerived) {
                "is even"
            } else if planned.amount > 0 {
                "gets back \(balance)"
            } else {
                "owes \(balance)"
            }
            text.append("\(person.name) paid \(format(person.paid)) and \(outcome).")
        }
        if isRounded, let unit = plan.unit {
            text.append("Rounded to \(format(unit)) per person, so these amounts can differ from exact shares by up to \(format(unit)).")
        }
        return text.joined(separator: "\n")
    }

    private static func rounded(_ amount: Decimal, _ digits: Int, _ mode: NSDecimalNumber.RoundingMode) -> Decimal {
        var amount = amount
        var result = Decimal()
        NSDecimalRound(&result, &amount, digits, mode)
        return result
    }

    private func isZero(_ shown: String, formatter: any ValueFormatting, locale: Locale, isMarketDerived: Bool) -> Bool {
        let zero = formatter.format(total.withAmount(0), locale: locale, isMarketDerived: isMarketDerived)
        return shown == zero || shown == "-" + zero || shown == "−" + zero
    }
}

public extension LineResult {
    /// What the results column shows for this line: a settle-up line's transfers, a lunar date, a value
    /// in words, or its value formatted. Empty when there is nothing to show.
    func formatted(with formatter: any ValueFormatting, locale: Locale) -> String {
        formattedParts(with: formatter, locale: locale).joined(separator: partSeparator)
    }

    /// Between the parts of the result on one row.
    var partSeparator: String { words == nil ? Settlement.separator : " " }

    /// The same in parts that may go on separate rows: each transfer of a settle-up line, each word of a
    /// value in words, or the one value.
    /// Empty when there is nothing to show.
    func formattedParts(with formatter: any ValueFormatting, locale: Locale) -> [String] {
        if let settlement {
            return settlement.summaryParts(formatter: formatter, locale: locale, isMarketDerived: isMarketDerived)
        }
        guard case let .value(value) = kind else { return [] }
        if let words { return words.text.components(separatedBy: " ") }
        if let lunar { return [lunar.text(with: formatter, locale: locale)] }
        let text = formatter.format(value, locale: locale, isMarketDerived: isMarketDerived)
        return text.isEmpty ? [] : [text]
    }
}

extension Value {
    /// The amount of a number, percentage, quantity or money; zero for a date.
    var amount: Decimal {
        switch self {
        case .number(let amount), .percentage(let amount), .quantity(let amount, _), .money(let amount, _): amount
        case .date: 0
        }
    }

    /// The same type and unit with another amount. A date stays as it is.
    func withAmount(_ amount: Decimal) -> Value {
        switch self {
        case .number: .number(amount)
        case .percentage: .percentage(amount)
        case .quantity(_, let unit): .quantity(amount, unit: unit)
        case .money(_, let code): .money(amount, currencyCode: code)
        case .date: self
        }
    }
}

import Foundation

/// The Vietnamese rules a monthly salary is worked out with, for a resident employee on a labour contract of three
/// months or more: one set for each period the figures hold. See `docs/vietnamese-notes.md`.
public struct SalaryLaw: Equatable, Sendable {
    public struct Bracket: Equatable, Sendable {
        /// Monthly taxable income above which the rate applies, up to `upper`.
        public let lower: Decimal
        public let upper: Decimal?
        public let rate: Decimal
    }

    /// The first day the set applies, in Vietnam: year, month, day.
    public let inForceFrom: [Int]
    /// The hover's words for when it applies: `from 1/7/2026 to 31/12/2026`.
    public let period: String
    /// Personal income tax law 109/2025/QH15 art. 10(1)(a), resolution 110/2025/UBTVQH15; from tax period 2026.
    public let taxpayerDeduction: Decimal
    /// Same article, (1)(b): for each dependant.
    public let dependantDeduction: Decimal
    /// Law 109/2025/QH15 art. 9(2), monthly column.
    public let brackets: [Bracket]
    /// Social insurance law 41/2024/QH15 art. 33(1)(a): the employee's share, to the retirement and death fund.
    public let socialRate: Decimal
    /// Decree 188/2025/NĐ-CP art. 6(1)(a), in force from 1 July 2025 by its art. 70(2): one third of 4.5%.
    public let healthRate: Decimal
    /// Decree 374/2025/NĐ-CP art. 4(1), within the 1% most of employment law 74/2025/QH15 art. 33(1)(a).
    public let unemploymentRate: Decimal
    /// The base salary, which is the reference level of the social and health insurance laws while it exists
    /// (law 41/2024/QH15 art. 141(13), law 51/2024/QH15 art. 3(3)(b)): decree 161/2026/NĐ-CP, from 1 July 2026.
    public let baseSalary: Decimal
    /// Social and health insurance are paid on at most 20 times the base salary (law 41/2024/QH15 art. 31(1)(đ),
    /// health insurance law art. 14(5) as amended by law 51/2024/QH15); unemployment insurance on at most
    /// 20 times the regional minimum wage (law 74/2025/QH15 art. 34(2)).
    public let capMultiple: Decimal
    /// Regional minimum monthly wages, regions I to IV.
    public let regionalMinimumWages: [Decimal]
    /// The decree that sets them.
    public let minimumWageDecree: String

    /// Each set, oldest first. Laws 52, 53 and 54/2026/QH16, in force from 1 March 2027, leave these figures as
    /// they are.
    public static let rules = [
        // Base salary from 1 July 2026 (decree 161/2026/NĐ-CP); minimum wages of decree 293/2025/NĐ-CP.
        law(from: [2026, 7, 1], period: "from 1/7/2026 to 31/12/2026",
            minimumWages: [5_310_000, 4_730_000, 4_140_000, 3_700_000], decree: "decree 293/2025/NĐ-CP"),
        // Decree 399/2026/NĐ-CP art. 3(1), in force from 1 January 2027 by its art. 5(1).
        law(from: [2027, 1, 1], period: "from 1/1/2027",
            minimumWages: [5_700_000, 5_080_000, 4_450_000, 4_040_000], decree: "decree 399/2026/NĐ-CP"),
    ]

    private static func law(from: [Int], period: String, minimumWages: [Decimal], decree: String) -> SalaryLaw {
        SalaryLaw(
            inForceFrom: from,
            period: period,
            taxpayerDeduction: 15_500_000,
            dependantDeduction: 6_200_000,
            brackets: [
                Bracket(lower: 0, upper: 10_000_000, rate: Decimal(5) / 100),
                Bracket(lower: 10_000_000, upper: 30_000_000, rate: Decimal(10) / 100),
                Bracket(lower: 30_000_000, upper: 60_000_000, rate: Decimal(20) / 100),
                Bracket(lower: 60_000_000, upper: 100_000_000, rate: Decimal(30) / 100),
                Bracket(lower: 100_000_000, upper: nil, rate: Decimal(35) / 100),
            ],
            socialRate: Decimal(8) / 100,
            healthRate: Decimal(15) / 1_000,
            unemploymentRate: Decimal(1) / 100,
            baseSalary: 2_530_000,
            capMultiple: 20,
            regionalMinimumWages: minimumWages,
            minimumWageDecree: decree
        )
    }

    /// The set in force on the day `date` is in Vietnam. Before the first set, the first set.
    public static func inForce(on date: Date) -> SalaryLaw {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Ho_Chi_Minh") ?? .gmt
        let day = calendar.dateComponents([.year, .month, .day], from: date)
        let today = [day.year ?? 0, day.month ?? 0, day.day ?? 0]
        return rules.last { !today.lexicographicallyPrecedes($0.inForceFrom) } ?? rules[0]
    }

    /// The hover's line on when the figures apply and to whom.
    public var scope: String {
        "Rules in force \(period), for a resident employee with a labour contract of three months or more."
    }

    /// The hover's line on where the figures come from.
    public var basis: String {
        "Basis: PIT law 109/2025/QH15 art. 9–10; social insurance law 41/2024/QH15 art. 31(1)(đ) and 33(1)(a); "
            + "health insurance decree 188/2025/NĐ-CP art. 6(1)(a) and health insurance law art. 14(5); "
            + "unemployment insurance decree 374/2025/NĐ-CP art. 4 and employment law 74/2025/QH15 art. 34(2); "
            + "base salary decree 161/2026/NĐ-CP; regional minimum wages \(minimumWageDecree)."
    }

    /// The hover's last line.
    public static let assumptions = "Estimate: monthly salary, insurance on the full gross up to the caps, no "
        + "allowances or tax-exempt income, region I unless given."

    /// The highest salary social and health insurance are paid on.
    public var socialCap: Decimal { capMultiple * baseSalary }

    /// The highest salary unemployment insurance is paid on, in region 1 to 4.
    public func unemploymentCap(region: Int) -> Decimal { capMultiple * regionalMinimumWages[region - 1] }

    public func familyDeduction(dependants: Int) -> Decimal {
        taxpayerDeduction + Decimal(dependants) * dependantDeduction
    }

    /// The employee's social, health and unemployment insurance on a monthly gross.
    func insurance(gross: Decimal, region: Int) -> (social: Decimal, health: Decimal, unemployment: Decimal) {
        let insured = min(gross, socialCap)
        return (insured * socialRate, insured * healthRate, min(gross, unemploymentCap(region: region)) * unemploymentRate)
    }

    func taxableIncome(gross: Decimal, dependants: Int, region: Int) -> Decimal {
        let paid = insurance(gross: gross, region: region)
        return max(0, gross - paid.social - paid.health - paid.unemployment - familyDeduction(dependants: dependants))
    }

    /// Tax on a monthly taxable income, bracket by bracket.
    func tax(onTaxable taxable: Decimal) -> [SalaryBreakdown.BracketTax] {
        brackets.compactMap { bracket in
            guard taxable > bracket.lower else { return nil }
            let top = bracket.upper.map { min(taxable, $0) } ?? taxable
            let portion = top - bracket.lower
            return SalaryBreakdown.BracketTax(bracket: bracket, portion: portion, tax: portion * bracket.rate)
        }
    }

    func net(gross: Decimal, dependants: Int, region: Int) -> Decimal {
        let paid = insurance(gross: gross, region: region)
        let tax = tax(onTaxable: taxableIncome(gross: gross, dependants: dependants, region: region))
            .reduce(Decimal(0)) { $0 + $1.tax }
        return gross - paid.social - paid.health - paid.unemployment - tax
    }

    /// The gross salary whose net is `net`. Net rises with gross in straight pieces that bend only where an
    /// insurance cap or a tax bracket starts, so the gross is found exactly on the piece that holds the net.
    func gross(forNet net: Decimal, dependants: Int, region: Int) -> Decimal {
        let caps = [socialCap, unemploymentCap(region: region)].sorted()
        // Where a bracket starts, as a gross: taxable income is itself straight between the caps.
        let thresholds = [Decimal(0)] + brackets.map(\.lower).filter { $0 > 0 }
        let deduction = familyDeduction(dependants: dependants)
        let taxBends = thresholds.map { threshold in
            Self.solve(target: threshold + deduction, bends: caps) { gross in
                let paid = insurance(gross: gross, region: region)
                return gross - paid.social - paid.health - paid.unemployment
            }
        }
        let bends = Array(Set(caps + taxBends)).sorted()
        return Self.solve(target: net, bends: bends) { self.net(gross: $0, dependants: dependants, region: region) }
    }

    /// The `x` at or above zero where a rising function that is straight between `bends` reaches `target`.
    private static func solve(target: Decimal, bends: [Decimal], _ f: (Decimal) -> Decimal) -> Decimal {
        guard target > 0 else { return 0 }
        var points = [Decimal(0)] + bends.filter { $0 > 0 }
        points.append((points.last ?? 0) + 1_000_000)
        for (low, high) in zip(points, points.dropFirst()) {
            let fLow = f(low), fHigh = f(high)
            if target <= fHigh || high == points.last {
                // `high` is the last point: the last piece goes on straight past it.
                return low + (target - fLow) * (high - low) / (fHigh - fLow)
            }
        }
        return 0
    }
}

/// A monthly salary worked out both ways, for the hover. Amounts are exact; only the hover rounds them.
public struct SalaryBreakdown: Equatable, Sendable {
    public struct BracketTax: Equatable, Sendable {
        public let bracket: SalaryLaw.Bracket
        /// The part of the taxable income in this bracket.
        public let portion: Decimal
        public let tax: Decimal
    }

    public let direction: SalaryDirection
    public let gross: Decimal
    public let dependants: Int
    public let region: Int
    public let socialInsurance: Decimal
    public let healthInsurance: Decimal
    public let unemploymentInsurance: Decimal
    public let familyDeduction: Decimal
    public let taxableIncome: Decimal
    public let brackets: [BracketTax]
    public let tax: Decimal
    public let net: Decimal
    public let law: SalaryLaw

    public init(direction: SalaryDirection, amount: Decimal, dependants: Int, region: Int?, law: SalaryLaw) {
        let region = region ?? 1
        let gross = direction == .grossToNet ? amount : law.gross(forNet: amount, dependants: dependants, region: region)
        let paid = law.insurance(gross: gross, region: region)
        let taxable = law.taxableIncome(gross: gross, dependants: dependants, region: region)
        let brackets = law.tax(onTaxable: taxable)
        let tax = brackets.reduce(Decimal(0)) { $0 + $1.tax }
        self.direction = direction
        self.gross = gross
        self.dependants = dependants
        self.region = region
        socialInsurance = paid.social
        healthInsurance = paid.health
        unemploymentInsurance = paid.unemployment
        familyDeduction = law.familyDeduction(dependants: dependants)
        taxableIncome = taxable
        self.brackets = brackets
        self.tax = tax
        // A net phrase keeps the net it was given, not one worked back from the gross.
        net = direction == .grossToNet ? gross - paid.social - paid.health - paid.unemployment - tax : amount
        self.law = law
    }

    /// The line's value: the net for a gross phrase, the gross for a net phrase.
    public var result: Decimal { direction == .grossToNet ? net : gross }

    public func explanation(formatter: any ValueFormatting, locale: Locale) -> String {
        func money(_ amount: Decimal) -> String { formatter.format(.money(amount, currencyCode: "VND"), locale: locale) }
        func percent(_ rate: Decimal) -> String {
            Decimal.FormatStyle.Percent(locale: locale).precision(.fractionLength(0...2)).format(rate)
        }
        let regionName = ["I", "II", "III", "IV"][region - 1]
        let people = dependants == 1 ? "1 dependant" : "\(dependants) dependants"
        var lines = [direction == .grossToNet
            ? "Net salary from a gross of \(money(gross)), \(people), region \(regionName)."
            : "Gross salary for a net of \(money(net)), \(people), region \(regionName)."]
        lines.append("Gross: \(money(gross))")
        func insurance(_ name: String, _ rate: Decimal, _ paid: Decimal, cap: Decimal, capName: String) -> String {
            let capped = gross > cap ? " of the cap \(money(cap)) (\(capName))" : ""
            return "\(name) \(percent(rate))\(capped): −\(money(paid))"
        }
        lines.append(insurance("Social insurance", law.socialRate, socialInsurance, cap: law.socialCap,
                               capName: "20 × base salary \(money(law.baseSalary))"))
        lines.append(insurance("Health insurance", law.healthRate, healthInsurance, cap: law.socialCap,
                               capName: "20 × base salary \(money(law.baseSalary))"))
        lines.append(insurance("Unemployment insurance", law.unemploymentRate, unemploymentInsurance,
                               cap: law.unemploymentCap(region: region),
                               capName: "20 × region \(regionName) minimum wage \(money(law.regionalMinimumWages[region - 1]))"))
        let deductionParts = dependants == 0 ? "" : " (\(money(law.taxpayerDeduction)) + \(dependants) × \(money(law.dependantDeduction)))"
        lines.append("Family deductions\(deductionParts): −\(money(familyDeduction))")
        lines.append("Taxable income: \(money(taxableIncome))")
        if brackets.isEmpty {
            lines.append("Personal income tax: \(money(0))")
        } else {
            let parts = brackets.map { "\(percent($0.bracket.rate)) × \(money($0.portion)) = \(money($0.tax))" }
            lines.append("Personal income tax: −\(money(tax)) (\(parts.joined(separator: "; ")))")
        }
        // Each line is rounded on its own: say so when they don't add up to the net as shown.
        let digits = formatter.fractionDigits(for: .money(net, currencyCode: "VND"), isMarketDerived: false) ?? 2
        func shown(_ amount: Decimal) -> Decimal {
            var amount = amount, rounded = Decimal()
            NSDecimalRound(&rounded, &amount, digits, .plain)
            return rounded
        }
        let parts = [socialInsurance, healthInsurance, unemploymentInsurance, tax].map(shown).reduce(0, +)
        lines.append("Net: \(money(net))\(shown(gross) - parts == shown(net) ? "" : " (rounded)")")
        let minimum = law.regionalMinimumWages[region - 1]
        if gross < minimum {
            lines.append("Below the region \(regionName) minimum wage of \(money(minimum)) for full-month work, "
                + "so insurance may differ.")
        }
        lines.append(law.scope)
        lines.append(law.basis)
        lines.append(SalaryLaw.assumptions)
        return lines.joined(separator: "\n")
    }
}

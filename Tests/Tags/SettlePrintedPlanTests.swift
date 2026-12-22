import Foundation
@testable import TallyEngine
import XCTest

/// What a settle-up line and its hover print must agree: each person's printed transfers add up to the balance
/// the hover prints, which is within one rounding step of the exact balance.
final class SettlePrintedPlanTests: XCTestCase {
    private let vietnamese = Locale(identifier: "vi_VN")
    private let english = Locale(identifier: "en_US")

    // MARK: Line and hover agree as printed

    func testLineAndHoverAgreeAsPrintedForGeneratedGroups() throws {
        var random = SplitMix(seed: 2026)
        var settings: [(label: String, locale: Locale, precision: Int, currency: String, scales: ClosedRange<Int>)] = [
            ("VND at 0 decimals", vietnamese, 0, " vnd", 0...3),
            ("USD at 2 decimals", english, 2, " USD", 0...4),
        ]
        for precision in 0...6 { settings.append(("numbers at \(precision) decimals", english, precision, "", 0...6)) }
        let reviewers: [[String]] = [
            Array(repeating: "0.04", count: 7) + ["0"], Array(repeating: "0.03", count: 7) + ["0"], ["2.0001", "0.9999", "0"],
            Array(repeating: "0.9941", count: 6) + ["1.9999", "8.0355"], Array(repeating: "0.9941", count: 3) + ["1.9999", "5.0178"],
            ["0", "0.01", "0.01"], ["0", "1", "1"], ["3", "5", "7", "20", "9", "5"], ["4.005", "1.995", "5.005", "0.995"],
        ]
        var checked = 0
        for setting in settings {
            var groups = reviewers.map { $0.compactMap { Decimal(string: $0, locale: Locale(identifier: "en_US_POSIX")) } }
            for _ in 0..<150 {
                let people = 2 + random.next(7)
                groups.append((0..<people).map { _ in random.amount(scales: setting.scales) })
            }
            var lines: [String] = []
            for (group, paid) in groups.enumerated() {
                let names = paid.indices.map { "p\(group)_\($0)" }
                for (name, amount) in zip(names, paid) {
                    let text = setting.locale == vietnamese ? "\(amount)".replacingOccurrences(of: ".", with: ",") : "\(amount)"
                    lines.append("\(text)\(setting.currency) #\(name)")
                }
                lines.append("split " + names.map { "#\($0)" }.joined(separator: " "))
            }
            let formatter = TallyFormatter(precision: setting.precision)
            let settlements = try evaluate(lines.joined(separator: "\n"), setting.locale).compactMap(\.settlement)
            XCTAssertEqual(settlements.count, groups.count, setting.label)
            for (settlement, paid) in zip(settlements, groups) {
                try checkPrinted(settlement, formatter: formatter, locale: setting.locale, label: "\(setting.label): \(paid)")
                checked += 1
            }
        }
        XCTAssertEqual(checked, 9 * (150 + reviewers.count))
    }

    func testMixedSizesAddUpAsPrinted() throws {
        let note = (Array(repeating: "0.9941", count: 6) + ["1.9999", "8.0355"]).enumerated()
            .map { "\($1) #\(String(UnicodeScalar(UInt8(97 + $0))))" }.joined(separator: "\n") + "\nsplit #a #b #c #d #e #f #g #h"
        XCTAssertEqual(try shown(note, english).last, "c→h 1.01 · d→h 1.01 · e→h 1.01 · f→h 1.01 · a→h 1 · b→h 1")
        let hover = try XCTUnwrap(evaluate(note, english).last?.settlement).explanation(formatter: TallyFormatter(precision: 6), locale: english)
        XCTAssertTrue(hover.contains("h paid 8.04 and gets back 6.04."), hover)
        XCTAssertTrue(hover.contains("g paid 2 and is even."), hover)
        XCTAssertTrue(hover.hasSuffix("Rounded to 0.01 per person, so these amounts can differ from exact shares by up to 0.01."), hover)
    }

    /// The reviewer's six payments: equal printed amounts follow the order the line lists the payers.
    func testEqualPrintedAmountsFollowTheListedOrder() throws {
        let note = "3 #a\n5 #b\n7 #c\n20 #d\n9 #e\n5 #f\nsplit #a #b #c #d #e #f"
        XCTAssertEqual(try shown(note, english).last, "a→d 5.17 · b→d 3.17 · f→d 3.17 · c→e 0.84 · c→d 0.33")
    }

    // MARK: Ties

    func testTiesRaiseWhoIsOwedFirst() throws {
        // Every balance is half a cent off; raising the two who are owed keeps the two pairs apart.
        XCTAssertEqual(try shown("4.005 USD #a\n1.995 USD #b\n5.005 USD #c\n0.995 USD #d\nsplit #a #b #c #d", english).last,
                       "d→c 2.01 USD · b→a 1.01 USD")
        // a owes two thirds of a cent: one cent, whichever order the line lists the people in.
        let cents = "0 USD #a\n0.01 USD #b\n0.01 USD #c\n"
        XCTAssertEqual(try shown(cents + "split #a #b #c", english).last, "a→b 0.01 USD")
        XCTAssertEqual(try shown(cents + "split #b #a #c", english).last, "a→b 0.01 USD")
        XCTAssertEqual(try shown(cents + "split #c #a #b", english).last, "a→c 0.01 USD")
        let dong = "0 vnd #a\n1 vnd #b\n1 vnd #c\n"
        XCTAssertEqual(try shown(dong + "split #a #b #c", vietnamese, precision: 0).last, "a→b 1 ₫")
        XCTAssertEqual(try shown(dong + "split #b #a #c", vietnamese, precision: 0).last, "a→b 1 ₫")
    }

    // MARK: Range

    func testOverflowWhileAddingTheLinesInOrderGivesTheRangeDiagnostic() throws {
        let huge = "2" + String(repeating: "0", count: 165)
        let results = try evaluate("\(huge) #a\n\(huge) #b\n-\(huge) #a\n-\(huge) #b\nsplit #a #b\nx = line5\ntotal", english)
        guard case let .error(diagnostic) = results[4].kind else { return XCTFail("\(results[4].kind)") }
        XCTAssertEqual(diagnostic.message, "Result is outside the supported range")
        XCTAssertNil(results[4].settlement)
        XCTAssertFalse(isValue(results[5]), "\(results[5].kind)")
        XCTAssertTrue(isError(results[6]), "\(results[6].kind)")
    }

    /// Amounts so large that the rounding step is beyond the digits Tally's numbers carry give the range error
    /// rather than transfers that don't add up.
    func testAmountsTooLargeForTheStepGiveTheRangeDiagnostic() throws {
        let tenTo37 = "1" + String(repeating: "0", count: 37)
        let tenTo39 = "1" + String(repeating: "0", count: 39)
        for note in [
            "\(tenTo37) #a\n1 #b\nsplit #a #b #c\nx = line3",
            "\(tenTo39) #a\n\(tenTo39) #b\n\(tenTo39) #c\n\(tenTo39.dropLast(2))10 #d\nsplit #a #b #c #d\nx = line5",
        ] {
            let results = try evaluate(note, english)
            let split = results[results.count - 2]
            guard case let .error(diagnostic) = split.kind else { XCTFail("\(note): \(split.kind)"); continue }
            XCTAssertEqual(diagnostic.message, "Result is outside the supported range", note)
            XCTAssertNil(split.settlement, note)
            XCTAssertFalse(isValue(results[results.count - 1]), "\(note): \(results[results.count - 1].kind)")
        }
    }

    /// Large amounts that people do split still work and add up as printed.
    func testOrdinaryLargeAmountsStillSplit() throws {
        let dong = "123.456.789.012 vnd #a\n987.654.321.098 vnd #b\n1 vnd #c\nsplit #a #b #c #d"
        let dongSettlement = try XCTUnwrap(evaluate(dong, vietnamese).last?.settlement)
        try checkPrinted(dongSettlement, formatter: TallyFormatter(precision: 0), locale: vietnamese, label: dong)
        XCTAssertEqual(try shown(dong, vietnamese, precision: 0).last,
                       "d→b 277.777.777.528 ₫ · c→b 277.777.777.527 ₫ · a→b 154.320.988.516 ₫")
        let dollars = "1000000000 USD #a\n0.01 USD #b\n999999999.99 USD #c\nsplit #a #b #c #d #e #f #g"
        let dollarSettlement = try XCTUnwrap(evaluate(dollars, english).last?.settlement)
        try checkPrinted(dollarSettlement, formatter: TallyFormatter(precision: 2), locale: english, label: dollars)
        XCTAssertTrue(isValue(try XCTUnwrap(evaluate(dollars, english).last)))
        let line = try XCTUnwrap(shown(dollars, english, precision: 2).last ?? nil)
        XCTAssertTrue(line.hasPrefix("e→a 285,714,285.72 USD · f→c 285,714,285.72 USD"), line)
    }

    /// Adding the lines checks the running sum and the one person whose subtotal changed, not everyone.
    func testRangeCheckDoesNotScanEveryPersonPerLine() throws {
        let people = 2_000
        let costs = (0..<20_000).map { "\([3, 2, 1, 0][$0 % 4]) #p\($0 % people)" }.joined(separator: "\n")
        let split = "\nsplit " + (0..<people).map { "#p\($0)" }.joined(separator: " ")
        func time(_ note: String) throws -> TimeInterval {
            let start = Date()
            _ = try evaluate(note, english)
            return Date().timeIntervalSince(start)
        }
        _ = try time(costs)
        let without = try time(costs)
        let with = try time(costs + split)
        // Scanning everyone after each line made the split take about eight times the rest of the note in a debug build.
        XCTAssertLessThan(with, without * 3 + 0.2, "without the split: \(without), with: \(with)")
    }

    // MARK: Rounding sentence

    /// The hover says it rounded whenever a rounded balance differs from the exact one, even if the exact one
    /// would print the same.
    func testRoundingSentenceFollowsTheAmounts() throws {
        let note = "0.03 #a\n-0.08 #b\n0.06 #c\nsplit #a #b #c"
        XCTAssertEqual(try shown(note, english, precision: 1).last, "b→c 0.1")
        let hover = try XCTUnwrap(evaluate(note, english).last?.settlement).explanation(formatter: TallyFormatter(precision: 1), locale: english)
        XCTAssertTrue(hover.contains("a paid 0 and is even."), hover)
        XCTAssertTrue(hover.hasSuffix("Rounded to 0.1 per person, so these amounts can differ from exact shares by up to 0.1."), hover)
        // Exact splits have nothing to say.
        for (exact, locale) in [("300 #a\nsplit #a #b #c", english),
                                ("Vé xe 1tr2 vnd #an\nKhách sạn 2tr4 vnd #minh\nĂn tối 850K vnd #lan\nCafe 150K vnd #hoa\n"
                                 + "split #an #minh #lan #hoa #tuan", vietnamese)] {
            for precision in [0, 2, 6] {
                let text = try XCTUnwrap(evaluate(exact, locale).last?.settlement)
                    .explanation(formatter: TallyFormatter(precision: precision), locale: locale)
                XCTAssertFalse(text.contains("Rounded"), text)
            }
        }
    }

    // MARK: Helpers

    private func checkPrinted(_ settlement: Settlement, formatter: TallyFormatter, locale: Locale, label: String) throws {
        let plan = settlement.plan(formatter: formatter, locale: locale)
        let line = settlement.summary(formatter: formatter, locale: locale)
        let hover = settlement.explanation(formatter: formatter, locale: locale).components(separatedBy: "\n")
        let names = settlement.people.map(\.name)
        let exact = settlement.people.map(\.balance.amount)
        // Only a group where everyone is exactly even has nothing to round.
        let step = plan.unit?.amount ?? 0
        if plan.unit == nil { XCTAssertTrue(exact.allSatisfy { $0 == 0 }, "\(label): no rounding step") }

        var printed: [Decimal] = []
        for (name, text) in zip(names, hover.dropFirst()) {
            XCTAssertTrue(text.hasPrefix("\(name) paid "), "\(label): \(text)")
            if text.hasSuffix(" and is even.") {
                printed.append(0)
            } else if let range = text.range(of: " and gets back ") {
                printed.append(try number(String(text[range.upperBound...].dropLast()), locale, label))
            } else if let range = text.range(of: " and owes ") {
                printed.append(-(try number(String(text[range.upperBound...].dropLast()), locale, label)))
            } else {
                XCTFail("\(label): \(text)")
                printed.append(0)
            }
        }

        var net = [Decimal](repeating: 0, count: names.count)
        var order: [(amount: Decimal, from: Int, to: Int)] = []
        if line == "settled" {
            XCTAssertTrue(printed.allSatisfy { $0 == 0 }, "\(label): settled, but the hover prints \(printed)")
        } else {
            for part in line.components(separatedBy: Settlement.separator) {
                let space = try XCTUnwrap(part.firstIndex(of: " "), label)
                let route = part[..<space].components(separatedBy: "→")
                let from = try XCTUnwrap(names.firstIndex(of: route[0]), label)
                let to = try XCTUnwrap(names.firstIndex(of: route[1]), label)
                let amount = try number(String(part[part.index(after: space)...]), locale, label)
                XCTAssertGreaterThan(amount, 0, "\(label): \(part)")
                XCTAssertTrue(exact[from] < 0 && exact[to] > 0 && printed[from] < 0 && printed[to] > 0,
                              "\(label): \(part) goes the wrong way")
                net[from] -= amount
                net[to] += amount
                order.append((amount, from, to))
            }
        }
        for index in names.indices {
            XCTAssertEqual(net[index], printed[index], "\(label): \(names[index]) on the line \(net[index]), in the hover \(printed[index])")
            XCTAssertLessThanOrEqual(abs(printed[index] - exact[index]), step,
                                     "\(label): \(names[index]) prints \(printed[index]) for \(exact[index]), step \(step)")
        }
        let sorted = order.sorted { ($1.amount, $0.from, $0.to) < ($0.amount, $1.from, $1.to) }
        XCTAssertTrue(sorted.elementsEqual(order) { $0 == $1 }, "\(label): \(line) is out of order")
    }

    /// `1.234,5 ₫`, `1,234.5 USD` or `-0.5`, as printed.
    private func number(_ text: String, _ locale: Locale, _ label: String) throws -> Decimal {
        var digits = String(text.split(separator: " ")[0])
        if locale == vietnamese {
            digits = digits.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: ".")
        } else {
            digits = digits.replacingOccurrences(of: ",", with: "")
        }
        return try XCTUnwrap(Decimal(string: digits.replacingOccurrences(of: "−", with: "-"), locale: Locale(identifier: "en_US_POSIX")),
                             "\(label): \(text)")
    }

    private func evaluate(_ note: String, _ locale: Locale) throws -> [LineResult] {
        try TallyEvaluator(parser: TallyParser(locale: locale)).evaluate(note, context: VietnameseNotesEnvironment.context)
    }

    private func shown(_ note: String, _ locale: Locale, precision: Int = 6) throws -> [String?] {
        try evaluate(note, locale).map { result in
            let text = result.formatted(with: TallyFormatter(precision: precision), locale: locale)
            return text.isEmpty ? nil : text
        }
    }

    private func isError(_ result: LineResult) -> Bool { if case .error = result.kind { true } else { false } }
    private func isValue(_ result: LineResult) -> Bool { if case .value = result.kind { true } else { false } }
}

/// A small seeded generator, so a failure can be replayed.
private struct SplitMix {
    var state: UInt64
    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /// 0 up to, not including, `bound`.
    mutating func next(_ bound: Int) -> Int { Int(next() % UInt64(bound)) }

    /// Mostly positive amounts of mixed sizes, with `scales` decimals; sometimes zero or negative.
    mutating func amount(scales: ClosedRange<Int>) -> Decimal {
        if next(8) == 0 { return 0 }
        let digits = [1, 2, 3, 4, 5, 7][next(6)]
        var significand: UInt64 = 1
        for _ in 0..<digits { significand *= 10 }
        let scale = scales.lowerBound + next(scales.count)
        let magnitude = next() % significand
        // A negative zero would be NaN.
        return Decimal(sign: magnitude != 0 && next(10) == 0 ? .minus : .plus, exponent: -scale, significand: Decimal(magnitude))
    }
}

import Foundation
@testable import TallyEngine
import XCTest

/// `chia đều #an #minh #lan`: who pays whom when the tagged costs above are split equally.
final class SettleUpTests: XCTestCase {
    private let vietnamese = Locale(identifier: "vi_VN")
    private let english = Locale(identifier: "en_US")
    private let owners = "Ăn tối 300K #an\nTaxi 120K #minh\nCafe 80K #an\nchia đều #an #minh #lan"

    // MARK: Results

    func testOwnersExample() throws {
        XCTAssertEqual(try shown(owners, vietnamese).last, "lan→an 166.666,67 · minh→an 46.666,67")
        XCTAssertEqual(try shown(owners, english).last, "lan→an 166,666.67 · minh→an 46,666.67")
        let result = try XCTUnwrap(evaluate(owners, english).last)
        XCTAssertEqual(result.kind, .value(.number(DecimalArithmetic.divide(500_000, 3))))
        XCTAssertEqual(try shown(owners.replacingOccurrences(of: "K #", with: "K vnd #"), vietnamese).last,
                       "lan→an 166.666,67 ₫ · minh→an 46.666,67 ₫")
    }

    func testEveryKeywordForm() throws {
        for keyword in ["chia đều", "chia deu", "split evenly", "split", "Chia đều", "CHIA ĐỀU", "Split Evenly", "SPLIT",
                        "chia đều".decomposedStringWithCanonicalMapping, "  chia   đều  "] {
            let note = "90 #a\n\(keyword) #a #b #c"
            XCTAssertEqual(try shown(note, english).last, "b→a 30 · c→a 30", keyword)
        }
        XCTAssertEqual(try shown("90 #a\nsplit #a #b #c // after dinner", english).last, "b→a 30 · c→a 30")
        XCTAssertEqual(try shown("90 #a\nsplit #a #b #c # note", english).last, "b→a 30 · c→a 30")
    }

    func testTwoToSixPeople() throws {
        for (note, expected) in [
            ("100 #a\nsplit #a #b", "b→a 50"),
            ("30 #a\n60 #b\n90 #c\nsplit #a #b #c", "a→c 30"),
            ("100 #a\n50 #b\nsplit #a #b #c #d", "c→a 37.5 · d→a 25 · d→b 12.5"),
            // Two groups settle among themselves: c pays b, and d and e pay a, in three transfers, not four.
            ("150 #a\n140 #b\n60 #c\n70 #d\n80 #e\nsplit #a #b #c #d #e", "c→b 40 · d→a 30 · e→a 20"),
            ("600 #an\n150 #lan\n50 #tuan\n400 #binh\nsplit #an #minh #lan #hoa #tuan #binh",
             "minh→an 200 · hoa→binh 200 · tuan→an 150 · lan→an 50"),
        ] {
            XCTAssertEqual(try shown(note, english).last, expected, note)
        }
    }

    func testSomeonePaidNothingOrEverything() throws {
        XCTAssertEqual(try shown("900 #a\nsplit #a #b #c", english).last, "b→a 300 · c→a 300")
        XCTAssertEqual(try shown("100 #a\n100 #b\nsplit #a #b #lan", english).last, "lan→a 33.34 · lan→b 33.33")
    }

    func testEveryoneEvenIsSettled() throws {
        XCTAssertEqual(try shown("50 #a\n50 #b\nsplit #a #b", english).last, "settled")
        XCTAssertEqual(try evaluate("50 #a\n50 #b\nsplit #a #b", english).last?.kind, .value(.number(50)))
        // Less than half a cent shows as zero, so it is left out.
        XCTAssertEqual(try shown("100.001 USD #a\n100 USD #b\nsplit #a #b", english).last, "settled")
        XCTAssertEqual(try shown("100.001 #a\n100 #b\nsplit #a #b", english).last, "b→a 0.0005")
        XCTAssertEqual(try shown("100.02 USD #a\n100 USD #b\n100.004 USD #c\nsplit #a #b #c", english).last,
                       "b→a 0.01 USD")
    }

    func testRoundingInDongAndInATwoDecimalCurrency() throws {
        // The balances are rounded so that they still add up: one person moves by a cent.
        XCTAssertEqual(try shown("100.000 vnd #a\nsplit #a #b #c", vietnamese).last, "c→a 33.333,34 ₫ · b→a 33.333,33 ₫")
        XCTAssertEqual(try shown("10 USD #a\n10 USD #b\nsplit #a #b #c", english).last, "c→a 3.34 USD · c→b 3.33 USD")
        XCTAssertEqual(try shown("100 EUR #a\nsplit #a #b #c #d #e #f #g", english).last,
                       "d→a 14.29 EUR · e→a 14.29 EUR · f→a 14.29 EUR · g→a 14.29 EUR · b→a 14.28 EUR · c→a 14.28 EUR")
        XCTAssertEqual(try shown("1.000.001 vnd #a\n333.333 vnd #b\nsplit #a #b #c #d #e #f #g", vietnamese).last,
                       "d→a 190.476,29 ₫ · e→a 190.476,29 ₫ · f→a 190.476,29 ₫ · g→a 190.476,29 ₫ · c→b 142.856,72 ₫ · "
                       + "c→a 47.619,56 ₫")
        XCTAssertEqual(try shown("1.000.001 vnd #a\n333.333 vnd #b\nsplit #a #b #c #d #e #f #g", vietnamese, precision: 0).last,
                       "f→a 190.477 ₫ · g→a 190.477 ₫ · c→a 190.476 ₫ · d→a 190.476 ₫ · e→b 142.857 ₫ · e→a 47.619 ₫")

        // The exact transfers settle the exact balances.
        for note in ["100.000 vnd #a\n1 vnd #b\nsplit #a #b #c", "10 USD #a\n0.01 USD #b\n7.77 USD #c\nsplit #a #b #c #d #e #f",
                     "1.000.001 vnd #a\n333.333 vnd #b\nsplit #a #b #c #d #e #f #g", "1 #a\n2 #b\nsplit #a #b #c #d #e #f #g"] {
            let locale = note.contains("vnd") ? vietnamese : english
            let settlement = try XCTUnwrap(evaluate(note, locale).last?.settlement, note)
            for person in settlement.people where person.balance.amount < 0 {
                let sent = settlement.transfers.filter { $0.from == person.name }.map(\.amount.amount).reduce(0, +)
                XCTAssertEqual(sent, -person.balance.amount, note)
            }
        }
    }

    func testTagsIgnoreCaseAndNamesAreWrittenAsTheSettleUpLine() throws {
        XCTAssertEqual(try shown("90 #AN\n30 #Minh\nsplit #An #mInh #Lan", english).last, "Lan→An 40 · mInh→An 10")
        XCTAssertEqual(try shown("90 #ăn\n30 #an\nsplit #Ăn #an", english).last, "an→Ăn 30")
        let decomposed = "#ăn".decomposedStringWithCanonicalMapping
        XCTAssertEqual(try shown("90 \(decomposed)\nsplit #Ăn #b", english).last, "b→Ăn 45")
    }

    func testTagsNotUsedAboveOweAFullShare() throws {
        XCTAssertEqual(try shown("90 #a\nsplit #a #zed #b", english).last, "zed→a 30 · b→a 30")
        let result = try XCTUnwrap(evaluate("90 #x\nsplit #a #b #lan", english).last)
        XCTAssertNil(result.settlement)
        XCTAssertEqual(result.kind, .comment)
        XCTAssertEqual(result.emptyReason, "No lines above are tagged #a, #b or #lan.")
    }

    func testATagListedTwiceCountsOnce() throws {
        XCTAssertEqual(try shown("90 #a\nsplit #a #b #a", english).last, "b→a 45")
        XCTAssertEqual(try shown("90 #a\nsplit #a #b #B #c", english).last, "b→a 30 · c→a 30")
    }

    func testFewerThanTwoPeopleIsPlainText() throws {
        for line in ["split #a", "chia đều #a", "chia đều #a #A", "split #a #a", "chia đều", "split evenly", "chia đều #",
                     "chia đ", "split #a #", "chia đều #a #b nhé", "chia đều #a và #b", "chia đều cho #a #b"] {
            let result = try XCTUnwrap(evaluate("90 #a\n\(line)", english).last)
            XCTAssertEqual(result.kind, .comment, line)
            XCTAssertNil(result.emptyReason, line)
            XCTAssertNil(result.settlement, line)
        }
    }

    func testMixedCurrenciesAndUnitsFollowTagTotals() throws {
        for pair in [("5 USD", "7 EUR"), ("5", "7 USD"), ("1 kg", "1 m")] {
            let split = try XCTUnwrap(evaluate("\(pair.0) #a\n\(pair.1) #b\nsplit #a #b", english).last)
            let total = try XCTUnwrap(evaluate("\(pair.0) #a\n\(pair.1) #a\n#a total", english).last)
            XCTAssertTrue(isError(split) && isError(total), "\(pair)")
            XCTAssertNil(split.settlement)
        }
        // A person's own lines must add up too.
        XCTAssertTrue(isError(try XCTUnwrap(evaluate("5 USD #a\n7 EUR #a\nsplit #a #b", english).last)))
        XCTAssertEqual(try shown("1 km #a\n500 m #b\nsplit #a #b", english).last, "b→a 0.25 km")
        XCTAssertEqual(try shown("500 m #b\n1 km #a\nsplit #a #b", english).last, "b→a 250 m")
        XCTAssertEqual(try shown("10 USD to VND #a\nsplit #a #b", vietnamese).last, "b→a 130.599,45 ₫")
    }

    func testALineWithTwoListedTagsIsAmbiguous() throws {
        let result = try XCTUnwrap(evaluate("Ăn 300K #an\nTaxi 120K #an #minh\nsplit #an #minh #lan", vietnamese).last)
        XCTAssertEqual(result.kind, .comment)
        XCTAssertNil(result.settlement)
        XCTAssertEqual(result.emptyReason,
                       "Line 2 is tagged #an and #minh, so it isn't clear who paid. Keep one of these tags on that line to split the costs.")
        // A second tag that isn't one of the people is fine: the line belongs to the listed one.
        XCTAssertEqual(try shown("90 #an #food\n30 #minh #food\nsplit #an #minh", english).last, "minh→an 30")
    }

    func testOnlyResultsOfTaggedLinesAboveCount() throws {
        let note = "90 #a\n1 / 0 #b\nghi chú thôi #b\n#a total\nsplit #a #b\n60 #b\nsplit #a #b"
        XCTAssertEqual(try shown(note, english), ["90", nil, nil, "90", "b→a 45", "60", "b→a 15"])
    }

    func testTwoSettleUpLinesInOneNote() throws {
        let note = "60 #a\n30 #b\nsplit #a #b\n90 #c\nsplit #a #b #c\nsplit #a #c"
        XCTAssertEqual(try shown(note, english), ["60", "30", "b→a 15", "90", "b→c 30", "a→c 15"])
    }

    func testSettleUpLinesNeverCountTowardOtherTotals() throws {
        let note = "60 #a\n30 #b\nsplit #a #b\n#a total\n#b total\ntotal"
        XCTAssertEqual(try shown(note, english), ["60", "30", "b→a 15", "60", "30", "90"])
    }

    func testReferencesGetOneShare() throws {
        let note = "Ăn tối 300K vnd #an\nTaxi 120K vnd #minh\nCafe 80K vnd #an\nchia đều #an #minh #lan\neach = line4\nprev\neach * 3\nline4 * 2"
        let results = try evaluate(note, vietnamese)
        let share = Value.money(DecimalArithmetic.divide(500_000, 3), currencyCode: "VND")
        XCTAssertEqual(results[3].kind, .value(share))
        XCTAssertEqual(results[4].kind, .value(share))
        XCTAssertEqual(results[5].kind, .value(share))
        XCTAssertEqual(try shown(note, vietnamese).suffix(4), ["166.666,67 ₫", "166.666,67 ₫", "500.000 ₫", "333.333,33 ₫"])
        XCTAssertEqual(try shown("90 #a\nsplit #a #b\nprev / 2", english).last, "22.5")
    }

    func testExplanation() throws {
        let settlement = try XCTUnwrap(evaluate(owners, vietnamese).last?.settlement)
        XCTAssertEqual(settlement.explanation(formatter: TallyFormatter(precision: 6), locale: vietnamese), """
        Split evenly between 3 people: 500.000 from 3 lines above, 166.666,67 each.
        an paid 380.000 and gets back 213.333,34.
        minh paid 120.000 and owes 46.666,67.
        lan paid 0 and owes 166.666,67.
        Rounded to 0,01 per person, so these amounts can differ from exact shares by up to 0,01.
        """)
        let even = try XCTUnwrap(evaluate("50 #a\n50 #b\nsplit #a #b", english).last?.settlement)
        XCTAssertEqual(even.explanation(formatter: TallyFormatter(precision: 6), locale: english), """
        Split evenly between 2 people: 100 from 2 lines above, 50 each.
        a paid 50 and is even.
        b paid 50 and is even.
        """)
    }

    func testColors() throws {
        let line = "chia đều #an #minh #lan // tối nay"
        let tokens = try XCTUnwrap(evaluate("90 #an\n" + line, english).last).tokens
        XCTAssertEqual(tokens.map(\.kind), [.keyword, .keyword, .tag, .tag, .tag, .comment])
        XCTAssertEqual(try evaluate("split #a #b", english)[0].tokens.map(\.kind), [.keyword, .tag, .tag])
        XCTAssertEqual(try evaluate("1 #a\n5 #b #a\nsplit #a #b", english)[2].tokens.map(\.kind), [.keyword, .tag, .tag])
    }

    func testMarketPricesFollowThroughToTheSettleUpLine() throws {
        let parser = TallyParser(locale: english)
        var check = MarketUsage()
        let flags = SourceLine.split("1 BTC to USD #a\nsplit #a #b\n10 #c\nsplit #c #d").map { check.visit(parser.parse($0)) }
        XCTAssertEqual(flags, [true, true, false, false])
    }

    // MARK: Review round 1

    /// Each person's shown transfers add up to their shown balance within one shown unit, nobody is shown
    /// paying more than they owe by more than one unit, and the line isn't `settled` while someone owes a unit.
    func testShownPlanAddsUpForEveryPerson() throws {
        let sevenPayers = { (amount: String) in (["a", "b", "c", "d", "e", "f", "g"].map { "\(amount) #\($0)" }
            + ["split #a #b #c #d #e #f #g #h"]).joined(separator: "\n") }
        XCTAssertEqual(try shown(sevenPayers("0.04 USD"), english).last, "h→a 0.01 USD · h→b 0.01 USD · h→c 0.01 USD · h→d 0.01 USD")
        XCTAssertEqual(try shown(sevenPayers("0.03 USD"), english).last, "h→a 0.01 USD · h→b 0.01 USD · h→c 0.01 USD")
        XCTAssertEqual(try shown(sevenPayers("0,04 vnd"), vietnamese).last, "h→a 0,01 ₫ · h→b 0,01 ₫ · h→c 0,01 ₫ · h→d 0,01 ₫")
        XCTAssertEqual(try shown(sevenPayers("0,03 vnd"), vietnamese).last, "h→a 0,01 ₫ · h→b 0,01 ₫ · h→c 0,01 ₫")
        XCTAssertEqual(try shown(sevenPayers("4 vnd"), vietnamese, precision: 0).last, "h→a 1 ₫ · h→b 1 ₫ · h→c 1 ₫ · h→d 1 ₫")

        let notes = [
            (sevenPayers("0.04 USD"), english, 6), (sevenPayers("0.03 USD"), english, 6), (sevenPayers("0,04 vnd"), vietnamese, 6),
            (sevenPayers("4 vnd"), vietnamese, 0), (sevenPayers("3 vnd"), vietnamese, 0), (sevenPayers("0.035 USD"), english, 6),
            ("100.000 vnd #a\n1 vnd #b\nsplit #a #b #c", vietnamese, 6), ("100.000 vnd #a\n1 vnd #b\nsplit #a #b #c", vietnamese, 0),
            ("10 USD #a\n0.01 USD #b\n7.77 USD #c\nsplit #a #b #c #d #e #f", english, 6),
            ("1.000.001 vnd #a\n333.333 vnd #b\nsplit #a #b #c #d #e #f #g", vietnamese, 6),
            ("1.000.001 vnd #a\n333.333 vnd #b\nsplit #a #b #c #d #e #f #g", vietnamese, 0),
            ("100 EUR #a\nsplit #a #b #c #d #e #f #g", english, 6), ("100 EUR #a\nsplit #a #b #c #d #e #f #g", english, 1),
            ("0.05 USD #a\n0.02 USD #b\n0.01 USD #c\nsplit #a #b #c #d #e #f #g #h #i", english, 6),
        ]
        for (note, locale, precision) in notes {
            let formatter = TallyFormatter(precision: precision)
            let label = "\(note) @\(precision)"
            let settlement = try XCTUnwrap(evaluate(note, locale).last?.settlement, label)
            let transfers = settlement.shownTransfers(formatter: formatter, locale: locale)
            for person in settlement.people {
                let digits = try XCTUnwrap(formatter.fractionDigits(for: person.balance, isMarketDerived: false))
                let unit = Decimal(sign: .plus, exponent: -digits, significand: 1)
                let shownBalance: Decimal = rounded(person.balance.amount, digits)
                let incoming: [Decimal] = transfers.filter { $0.to == person.name }.map { rounded($0.amount.amount, digits) }
                let outgoing: [Decimal] = transfers.filter { $0.from == person.name }.map { rounded($0.amount.amount, digits) }
                let received: Decimal = incoming.reduce(0, +)
                let sent: Decimal = outgoing.reduce(0, +)
                XCTAssertLessThanOrEqual(abs(received - sent - shownBalance), unit, "\(label): \(person.name)")
                if person.balance.amount < 0 { XCTAssertLessThanOrEqual(sent, -person.balance.amount + unit, "\(label): \(person.name)") }
                if person.balance.amount.magnitude >= unit {
                    XCTAssertNotEqual(settlement.summary(formatter: formatter, locale: locale), "settled", label)
                }
            }
        }
    }

    func testHoverDescribesTheShownPlan() throws {
        let note = (["a", "b", "c", "d", "e", "f", "g"].map { "0.03 USD #\($0)" } + ["split #a #b #c #d #e #f #g #h"]).joined(separator: "\n")
        let settlement = try XCTUnwrap(evaluate(note, english).last?.settlement)
        let hover = settlement.explanation(formatter: TallyFormatter(precision: 6), locale: english)
        XCTAssertTrue(hover.contains("a paid 0.03 USD and gets back 0.01 USD."), hover)
        XCTAssertTrue(hover.contains("d paid 0.03 USD and is even."), hover)
        XCTAssertTrue(hover.contains("h paid 0 USD and owes 0.03 USD."), hover)
        XCTAssertTrue(hover.hasSuffix("Rounded to 0.01 USD per person, so these amounts can differ from exact shares by up to 0.01 USD."),
                      hover)
        // Without rounding differences there is no note.
        XCTAssertFalse(try XCTUnwrap(evaluate("90 #a\nsplit #a #b #c", english).last?.settlement)
            .explanation(formatter: TallyFormatter(precision: 6), locale: english).contains("Rounded"))
    }

    /// One step for the whole line, the coarsest any balance prints with: b's 0.0001 rounds away beside a's 1.0001,
    /// and the hover says so, rather than the line printing a payment the hover's balances don't add up to.
    func testTinyBalancesBesideLargeOnesRoundAway() throws {
        let note = "2.0001 #a\n0.9999 #b\nsplit #a #b #c"
        XCTAssertEqual(try shown(note, english).last, "c→a 1")
        XCTAssertEqual(try shown(note, english, precision: 2).last, "c→a 1")
        let hover = try XCTUnwrap(evaluate(note, english).last?.settlement).explanation(formatter: TallyFormatter(precision: 6), locale: english)
        XCTAssertTrue(hover.contains("a paid 2 and gets back 1."), hover)
        XCTAssertTrue(hover.contains("b paid 1 and is even."), hover)
        XCTAssertTrue(hover.hasSuffix("Rounded to 0.01 per person, so these amounts can differ from exact shares by up to 0.01."), hover)
        // On their own, small balances keep their digits.
        XCTAssertEqual(try shown("0.0003 #a\nsplit #a #b #c", english).last, "b→a 0.0001 · c→a 0.0001")
    }

    func testTemperaturesAddUpLikeTotals() throws {
        let note = "0 °C #a\n32 °F #b\n50 °F #b\nsplit #a #b\ntotal"
        let results = try evaluate(note, english)
        XCTAssertEqual(try shown(note, english)[3], "a→b 5 °C")
        XCTAssertEqual(try shown(note, english)[4], "10 °C")
        let celsius = try XCTUnwrap(TallyUnits().unit(for: "°C"))
        XCTAssertEqual(results[3].kind, .value(.quantity(5, unit: celsius)))
    }

    func testOutOfRangeAmountsGiveTheRangeDiagnostic() throws {
        let huge = "1" + String(repeating: "0", count: 165)
        let overflow = try XCTUnwrap(evaluate("\(huge) #a\nsplit #a #b #c #d #e #f #g\nx = line2", english))
        guard case let .error(diagnostic) = overflow[1].kind else { return XCTFail("\(overflow[1].kind)") }
        XCTAssertEqual(diagnostic.message, "Result is outside the supported range")
        XCTAssertNil(overflow[1].settlement)
        XCTAssertFalse(isValue(overflow[2]))

        let tiny = "0." + String(repeating: "0", count: 99) + "1"
        let underflow = try evaluate("\(tiny) USD #a\nsplit #a #b #c\nx = line2", english)
        for result in underflow {
            let text = result.formatted(with: TallyFormatter(precision: 6), locale: english)
            XCTAssertFalse(text.contains("NaN"), text)
            if let settlement = result.settlement {
                XCTAssertFalse(settlement.share.amount.isNaN)
                XCTAssertTrue(settlement.people.allSatisfy { !$0.balance.amount.isNaN })
                XCTAssertEqual(text, "settled")
            }
        }
        XCTAssertTrue(isError(underflow[1]) || isValue(underflow[2]), "\(underflow[1].kind) / \(underflow[2].kind)")
    }

    func testRepeatedSettleUpLinesDoNotRepeatTheWork() throws {
        let costs = Array(repeating: "1 #a", count: 3_000).joined(separator: "\n")
        func time(_ note: String) throws -> TimeInterval {
            let start = Date()
            _ = try evaluate(note, english)
            return Date().timeIntervalSince(start)
        }
        _ = try time(costs + "\nsplit #a #b")
        let one = try time(costs + "\nsplit #a #b")
        let thirty = try time(costs + String(repeating: "\nsplit #a #b", count: 30))
        XCTAssertLessThan(thirty, one * 2 + 0.05, "one: \(one), thirty: \(thirty)")

        let sixteen = (0..<15).map { "100 #p\($0)" }.joined(separator: "\n")
        let split = "\nsplit " + (0..<16).map { "#p\($0)" }.joined(separator: " ")
        let single = try time(sixteen + split)
        let repeated = try time(sixteen + String(repeating: split, count: 30))
        XCTAssertLessThan(repeated, single * 3 + 0.05, "one: \(single), thirty: \(repeated)")
    }

    // MARK: Transfers

    func testTransfersAreFewestAndSettleEveryBalance() {
        for balances: [Decimal] in [[5, 4, -4, -3, -2], [3, 3, -2, -2, -2], [1, -1, 2, -2, 3, -3], [10, -10], [0, 0],
                                    [7, -1, -1, -1, -1, -1, -1, -1, 0]] {
            let transfers = Settlement.transfers(balances: balances)
            var remaining = balances
            for transfer in transfers {
                XCTAssertLessThan(balances[transfer.from], 0)
                XCTAssertGreaterThan(balances[transfer.to], 0)
                remaining[transfer.from] += transfer.amount
                remaining[transfer.to] -= transfer.amount
            }
            XCTAssertEqual(remaining, balances.map { _ in 0 }, "\(balances)")
            XCTAssertEqual(transfers.count, fewest(balances), "\(balances)")
        }
    }

    func testManyPeopleStillSettleInAtMostOneFewerTransfers() {
        let balances = (0..<20).map { Decimal($0 - 9) } + [Decimal(-10)]
        XCTAssertEqual(balances.reduce(0, +), 0)
        let transfers = Settlement.transfers(balances: balances)
        XCTAssertLessThanOrEqual(transfers.count, balances.filter { $0 != 0 }.count - 1)
        var remaining = balances
        for transfer in transfers {
            remaining[transfer.from] += transfer.amount
            remaining[transfer.to] -= transfer.amount
        }
        XCTAssertEqual(remaining, balances.map { _ in 0 })
    }

    // MARK: Helpers

    /// The fewest transfers by brute force: people with a balance minus the most groups that cancel out.
    private func fewest(_ balances: [Decimal]) -> Int {
        let open = balances.filter { $0 != 0 }
        func groups(_ items: [Decimal]) -> Int {
            guard let first = items.first else { return 0 }
            let rest = Array(items.dropFirst())
            var best = 0
            for mask in 0..<(1 << rest.count) {
                let chosen = rest.indices.filter { mask & (1 << $0) != 0 }
                guard first + chosen.map({ rest[$0] }).reduce(0, +) == 0 else { continue }
                best = max(best, 1 + groups(rest.indices.filter { mask & (1 << $0) == 0 }.map { rest[$0] }))
            }
            return best
        }
        return open.count - groups(open)
    }

    private func rounded(_ amount: Decimal, _ digits: Int) -> Decimal {
        var value = amount
        var result = Decimal()
        NSDecimalRound(&result, &value, digits, .plain)
        return result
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

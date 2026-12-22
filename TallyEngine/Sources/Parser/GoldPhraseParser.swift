import Foundation

/// Gold phrases: `2 chỉ vàng`, `1 lượng SJC`, `vàng nhẫn mua vào`, and `50tr sang chỉ vàng`.
/// Their words mean gold only together, so `3 cây bút`, `chỉ 200K` and `Áo vàng 350K` read as before.
/// `vàng` alone is one lượng of SJC gold as a whole line or in a calculation, unless the note has a
/// variable with that name.
extension LineExpressionParser {
    private static let goldWeights: [String: GoldWeight] = [
        "lượng": .luong, "luong": .luong, "cây": .cay, "cay": .cay,
        "chỉ": .chi, "chi": .chi, "phân": .phan, "phan": .phan,
    ]
    private static let goldWords: Set<String> = ["vàng", "vang"]

    static func isGoldWord(_ word: String) -> Bool { goldWords.contains(normalizedVietnameseWord(word)) }
    private static let goldTypes: [String: GoldType] = [
        "sjc": .sjcBar, "miếng": .sjcBar, "mieng": .sjcBar, "nhẫn": .ring, "nhan": .ring,
    ]

    /// After a label or other words, or in a list, as in `Màu: vàng`, `Loại: vàng SJC` or `- vàng`, gold is a
    /// description unless it has an amount with a weight, or a weight to convert to.
    var goldNeedsWeight: Bool { hasLabel || isTrailingAmount || isListItem }

    private var isListItem: Bool { lexemes.first.map { ["-", "−", "+"].contains($0.grammarText) } ?? false }

    /// A gold phrase that starts at `start`, and how many words it has. With `needsWeight`, it must start
    /// with a weight, as after an amount.
    func goldPhrase(at start: Int, needsWeight: Bool) -> (measure: GoldMeasure, count: Int)? {
        var index = start
        func word(_ offset: Int = 0) -> String? {
            let position = index + offset
            guard position < codeEnd, lexemes[position].isWord, lexemes[position].highlight == .identifier else { return nil }
            return Self.normalizedVietnameseWord(lexemes[position].spelling)
        }

        let weight = word().flatMap { Self.goldWeights[$0] }
        if weight != nil { index += 1 } else if needsWeight { return nil }

        var type = GoldType.sjcBar
        if let first = word(), Self.goldWords.contains(first) {
            index += 1
            if let name = word(), let named = Self.goldTypes[name] {
                type = named
                index += 1
                // `vàng miếng SJC`
                if named == .sjcBar, name != "sjc", word() == "sjc" { index += 1 }
            }
        } else if weight != nil, word() == "sjc" {
            // `1 lượng SJC`: the brand says it is gold.
            index += 1
        } else {
            return nil
        }

        var side = GoldSide.sell
        switch word() {
        case "mua":
            side = .buy
            index += ["vào", "vao"].contains(word(1)) ? 2 : 1
        case "bán", "ban":
            index += ["ra"].contains(word(1)) ? 2 : 1
        default:
            break
        }
        let count = index - start
        guard count > 1 || readsGoldWord else { return nil }
        return (GoldMeasure(type: type, side: side, weight: weight ?? .luong), count)
    }

    /// Reads the gold phrase at the cursor as the price of its weight, coloring its words. `vàng` alone
    /// keeps the color of a name, as while the rest of the line is typed.
    mutating func parseGoldPhrase(needsWeight: Bool) -> Expression? {
        guard let (measure, count) = goldPhrase(at: cursor, needsWeight: needsWeight) else { return nil }
        let first = lexemes[cursor].range
        let last = lexemes[cursor + count - 1].range
        for index in cursor..<(cursor + count) where count > 1 {
            let word = Self.normalizedVietnameseWord(lexemes[index].spelling)
            lexemes[index].highlight = Self.goldWeights[word] != nil ? .unit
                : Self.goldWords.contains(word) || Self.goldTypes[word] != nil ? .currency : .keyword
        }
        cursor += count
        return spanning(.gold(measure), from: first, through: last)
    }

    /// `1 oz gold`: an amount of world gold, a troy ounce each, priced like the currency code `XAU`.
    mutating func parseWorldGold(of amount: Expression) -> Expression? {
        guard let unit = current, unit.isWord, ["oz", "ounce", "ounces"].contains(unit.grammarText),
              let gold = peek(1), gold.isWord, gold.grammarText == "gold" else { return nil }
        lexemes[cursor].highlight = .unit
        lexemes[cursor + 1].highlight = .currency
        cursor += 2
        return spanning(.money(amount, currencyCode: "XAU"), from: amount.range, through: gold.range)
    }

    /// The gold phrase at `start` that `operand` converts to. A weight or a date cannot, so a destination
    /// after one reads as before.
    private func goldDestination(of operand: Expression, at start: Int) -> (measure: GoldMeasure, count: Int)? {
        switch conversionFamily(of: operand) {
        case .unit, .timeZone: nil
        case .currency, .ambiguous: goldPhrase(at: start, needsWeight: goldNeedsWeight)
        }
    }

    /// Reads the gold phrase at the cursor as what `operand` converts to.
    mutating func parseGoldDestination(of operand: Expression) -> Expression? {
        let start = cursor
        guard let (measure, count) = goldDestination(of: operand, at: start),
              let gold = parseGoldPhrase(needsWeight: goldNeedsWeight) else { return nil }
        let word = count == 1 ? lexemes[start].spelling : nil
        if word != nil { lexemes[start].highlight = .currency }
        return spanning(.conversion(operand, to: .gold(measure, word: word)), from: operand.range, through: gold.range)
    }

    /// Whether `sang` converts here: from gold to a currency, as in `1 lượng SJC sang USD`, or to gold, as in
    /// `50tr sang chỉ vàng`. Elsewhere it stays a word.
    func convertsWithSang(after left: Expression, at index: Int) -> Bool {
        guard index < codeEnd, lexemes[index].isWord, lexemes[index].grammarText == "sang" else { return false }
        if left.containsGold, index + 1 < codeEnd, Self.currencyCode(for: lexemes[index + 1].spelling) != nil { return true }
        return goldDestination(of: left, at: index + 1) != nil
    }
}

extension Expression {
    /// The expression prices gold, as `2 chỉ vàng` and `(1 + 1) lượng SJC` do.
    var containsGold: Bool {
        switch kind {
        case .gold: true
        case .binary(_, let left, let right), .percentOf(let left, let right), .percentChange(let left, let right, _):
            left.containsGold || right.containsGold
        case .unary(_, let operand), .percentage(let operand): operand.containsGold
        default: false
        }
    }
}

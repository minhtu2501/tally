import Foundation

/// Lunar calendar phrases: `hôm nay âm lịch`, `15/7 âm sang dương`, `Tết 2027 sang dương`, and
/// `còn bao nhiêu ngày đến Tết`. A line is one only when the whole of it is one of these phrases, with an optional
/// `name =` before it, `?` after it and a `//` comment. Anything else, including a half-typed phrase, a tag, or
/// `Tết` alone, reads as before. Words are matched in any case and Unicode form, with or without accents, and
/// dates are day first whatever the number format.
struct LunarPhraseParser {
    private var lexemes: [ParserLexeme]
    private let end: Int
    private var cursor = 0
    private var references: [LineReference] = []
    /// Each word folded once, as `folded` gives it.
    private var folds: [String?] = []

    init?(_ lexemes: [ParserLexeme]) {
        self.lexemes = lexemes
        var end = lexemes.count
        if let last = lexemes.last, case .trivia = last.kind, last.highlight == .comment { end -= 1 }
        if end > 0, lexemes[end - 1].spelling == "?" { end -= 1 }
        guard end > 1, !lexemes[..<end].contains(where: { if case .tag = $0.kind { true } else { false } }) else { return nil }
        self.end = end
    }

    static func parse(_ lexemes: [ParserLexeme]) -> ParsedLine? {
        // Every phrase has `âm`, `dương`, `đến` or `tới`; most lines have none, and are left at a glance.
        guard var parser = LunarPhraseParser(lexemes), lexemes[..<parser.end].contains(where: isKeyword) else { return nil }
        parser.folds = lexemes.map { $0.isWord ? folded($0.spelling) : nil }
        return parser.parseLine()
    }

    private mutating func parseLine() -> ParsedLine? {
        var name: String?
        if end > 2, lexemes[1].grammarText == "=", lexemes[0].isWord, lexemes[0].highlight == .identifier {
            name = lexemes[0].spelling
            lexemes[1].highlight = .operator
            cursor = 2
        }
        guard let (expression, display) = parsePhrase(), cursor == end else { return nil }
        if end < lexemes.count, lexemes[end].spelling == "?" { lexemes[end].highlight = .keyword }
        let kind: ParsedLine.Kind = name.map { .assignment(name: $0, expression: expression) } ?? .expression(expression)
        let text = lexemes.compactMap { lexeme -> Token? in
            if case .trivia = lexeme.kind { return Token(kind: lexeme.highlight, range: lexeme.range) }
            return nil
        }
        return ParsedLine(kind: kind, tokens: lexemes.map { Token(kind: $0.highlight, range: $0.range) },
                          textTokens: text, assignedName: name, references: references,
                          lunarDisplay: display)
    }

    private mutating func parsePhrase() -> (Expression, LunarDisplay)? {
        let start = cursor
        // `còn bao nhiêu ngày đến Tết`
        for question in [["con", "bao", "nhieu", "ngay"], ["bao", "nhieu", "ngay", "nua"], ["may", "ngay", "nua"], ["con", "may", "ngay"]] {
            cursor = start
            guard words(question), words(["den"]) || words(["toi"]) else { continue }
            if let target = tet() ?? lunar() ?? solarDate() { return (target, .dayCount) }
            return nil
        }
        cursor = start
        // `15/7 âm sang dương`, `Tết 2027 sang dương lịch`
        if let date = lunar() ?? tet(), words(["sang"]), words(["duong"]) {
            _ = words(["lich"])
            return (date, .solarDate)
        }
        // `21/12/2026 âm lịch` is a solar date to show in the lunar calendar.
        cursor = start
        // `hôm nay âm lịch`, `21/12/2026 sang âm`
        guard let date = solar() else { return nil }
        if !words(["am", "lich"]) {
            guard words(["sang"]), words(["am"]) else { return nil }
            _ = words(["lich"])
        }
        return (date, .lunarDate)
    }

    // MARK: Words

    private static let keywords: Set<String> = ["am", "duong", "den", "toi"]
    private static let keywordInitials: Set<Unicode.Scalar> = ["a", "A", "â", "Â", "d", "D", "đ", "Đ", "t", "T"]
    /// `âm`, `dương`, `đến`, `tới`: an m, g, n or i, with or without its accent, composed or not.
    private static let keywordFinals: Set<Unicode.Scalar> = [
        "m", "M", "g", "G", "n", "N", "i", "I", "ì", "í", "ỉ", "ĩ", "ị", "Ì", "Í", "Ỉ", "Ĩ", "Ị",
    ]

    /// Whether the lexeme is one of `keywords`, folding only the few words that could be.
    private static func isKeyword(_ lexeme: ParserLexeme) -> Bool {
        guard lexeme.isWord, let first = lexeme.spelling.unicodeScalars.first, keywordInitials.contains(first),
              let last = lexeme.spelling.unicodeScalars.last, keywordFinals.contains(last) || (0x300...0x36F).contains(last.value),
              lexeme.spelling.count <= 5 else { return false }
        return keywords.contains(folded(lexeme.spelling))
    }

    static func folded(_ word: String) -> String {
        LineExpressionParser.normalizedVietnameseWord(word).folding(options: .diacriticInsensitive, locale: nil)
            .replacingOccurrences(of: "đ", with: "d")
    }

    /// Reads these words, coloring them as keywords, or nothing.
    private mutating func words(_ expected: [String]) -> Bool {
        guard cursor + expected.count <= end else { return false }
        for (offset, word) in expected.enumerated() {
            let lexeme = lexemes[cursor + offset]
            guard lexeme.isWord, folds[cursor + offset] == word else { return false }
        }
        for index in cursor..<(cursor + expected.count) { lexemes[index].highlight = .keyword }
        cursor += expected.count
        return true
    }

    // MARK: Dates

    /// `D/M` or `D/M/YYYY`, glued together, and where it starts.
    private mutating func dayMonth() -> (day: Int, month: Int, year: Int?)? {
        func integer(_ index: Int, digits: ClosedRange<Int>) -> Int? {
            guard index < end, case .number = lexemes[index].kind, digits.contains(lexemes[index].spelling.count),
                  lexemes[index].spelling.allSatisfy(\.isASCII), lexemes[index].spelling.allSatisfy(\.isNumber) else { return nil }
            return Int(lexemes[index].spelling)
        }
        func slash(_ index: Int) -> Bool {
            index < end && lexemes[index].spelling == "/" && lexemes[index].range.location == lexemes[index - 1].end
                && index + 1 < end && lexemes[index + 1].range.location == lexemes[index].end
        }
        guard let day = integer(cursor, digits: 1...2), slash(cursor + 1), let month = integer(cursor + 2, digits: 1...2) else { return nil }
        var count = 3
        var year: Int?
        if slash(cursor + 3) {
            guard let full = integer(cursor + 4, digits: 4...4) else { return nil }
            year = full
            count = 5
        }
        // `15/7/20` is a division, as `1/1/2027 + 1` is.
        if cursor + count < end, ["/", "*", "%", "^"].contains(lexemes[cursor + count].spelling) { return nil }
        for index in cursor..<(cursor + count) { lexemes[index].highlight = .date }
        cursor += count
        return (day, month, year)
    }

    /// `15/7 âm`, `15/6 nhuận âm lịch`, `15/7/2027 âm`.
    private mutating func lunar() -> Expression? {
        let start = cursor
        guard let date = dayMonth() else { return nil }
        let isLeap = words(["nhuan"])
        guard words(["am"]) else {
            cursor = start
            return nil
        }
        _ = words(["lich"])
        return expression(.lunar(day: date.day, month: date.month, year: date.year, isLeap: isLeap), from: start)
    }

    /// `Tết` or `Tết 2027`.
    private mutating func tet() -> Expression? {
        let start = cursor
        guard words(["tet"]) else { return nil }
        var year: Int?
        if cursor < end, case .number = lexemes[cursor].kind, lexemes[cursor].spelling.count == 4,
           lexemes[cursor].spelling.allSatisfy({ $0.isASCII && $0.isNumber }) {
            year = Int(lexemes[cursor].spelling)
            lexemes[cursor].highlight = .number
            cursor += 1
        }
        return expression(.tet(year: year), from: start)
    }

    /// `2027-01-01` or `1/1/2027`.
    private mutating func solarDate() -> Expression? {
        let start = cursor
        if cursor < end, case .date = lexemes[cursor].kind {
            // `2027-02-30 âm lịch` is text, as it was before lunar phrases.
            let digits = lexemes[cursor].spelling.prefix(10).split(separator: "-").compactMap { Int($0) }
            guard digits.count == 3, Self.exists(day: digits[2], month: digits[1], year: digits[0]) else { return nil }
            cursor += 1
            return expression(.literal(lexemes[start].spelling, timeZone: nil), from: start)
        }
        guard let date = dayMonth() else { return nil }
        // A date that does not exist, such as `30/2/2027` while `30/2/2027 âm` is typed, is not a solar date.
        guard let year = date.year, Self.exists(day: date.day, month: date.month, year: year) else {
            cursor = start
            return nil
        }
        let text = String(format: "%04d-%02d-%02d", year, date.month, date.day)
        return expression(.literal(text, timeZone: nil), from: start)
    }

    /// A solar date to show in the lunar calendar. A variable, `prev` or `lineN` may turn out not to be a date; the
    /// evaluator leaves the line as text then.
    private mutating func solar() -> Expression? {
        let start = cursor
        for (spoken, date) in [(["hom", "nay"], DateExpression.today), (["ngay", "mai"], .tomorrow), (["hom", "qua"], .yesterday)]
        where words(spoken) {
            return expression(date, from: start)
        }
        if let date = solarDate() { return date }
        guard cursor < end, lexemes[cursor].isWord else { return nil }
        let lexeme = lexemes[cursor]
        let kind: Expression.Kind
        switch lexeme.grammarText {
        case "today": kind = .date(.today)
        case "tomorrow": kind = .date(.tomorrow)
        case "yesterday": kind = .date(.yesterday)
        case "prev": kind = .previous
        default:
            guard lexeme.highlight == .identifier, !["am", "sang", "tet"].contains(folds[cursor] ?? "") else { return nil }
            kind = .variable(lexeme.spelling)
            if let target = LineReference.target(of: lexeme.spelling) {
                references.append(LineReference(target: target, range: lexeme.range))
            }
        }
        cursor += 1
        if case .date = kind { lexemes[start].highlight = .keyword }
        return Expression(kind: kind, range: lexeme.range)
    }

    private static func exists(day: Int, month: Int, year: Int) -> Bool {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let parts = DateComponents(year: year, month: month, day: day)
        return calendar.date(from: parts).map { calendar.dateComponents([.year, .month, .day], from: $0) == parts } ?? false
    }

    private func expression(_ date: DateExpression, from start: Int) -> Expression {
        let last = lexemes[cursor - 1]
        let range = SourceRange(location: lexemes[start].range.location, length: last.end - lexemes[start].range.location)
        return Expression(kind: .date(date), range: range)
    }
}

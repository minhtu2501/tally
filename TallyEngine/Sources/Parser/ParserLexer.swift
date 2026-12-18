import Foundation

struct ParserLexeme {
    enum Kind {
        case number(Decimal, NumberScale)
        case date
        case word
        case punctuation
        case trivia
        /// A `#tag`, as its `TagName` key.
        case tag(String)
        /// `$FPT`.
        case ticker(StockTicker)
        case invalid(String)
    }

    let kind: Kind
    let spelling: String
    let range: SourceRange
    var highlight: Token.Kind

    var end: Int { range.location + range.length }

    var grammarText: String {
        if case .word = kind { return spelling.lowercased() }
        return spelling
    }

    /// A number or date, or a misspelled one such as `1,23,4`.
    var startsWithAmount: Bool { range.length > 0 && spelling.first?.isNumber == true }

    var isWord: Bool {
        if case .word = kind { return true }
        return false
    }

    var isTicker: Bool {
        if case .ticker = kind { return true }
        return false
    }
}

/// How digits are grouped and where the fraction starts, derived from the user's number locale.
enum NumberSeparators: Equatable, Sendable {
    /// `1,234.5`: comma groups, period decimal. This is Tally's original behaviour.
    case periodDecimal
    /// `1.234,5`: period groups, comma decimal, as in Vietnamese, German, and many other locales.
    case commaDecimal

    init(locale: Locale) {
        self = locale.decimalSeparator == "," ? .commaDecimal : .periodDecimal
    }

    var decimal: Character { self == .commaDecimal ? "," : "." }
    var grouping: Character { self == .commaDecimal ? "." : "," }
}

enum TagName {
    /// Tags match whatever their case and Unicode form, and keep their diacritics: `#an` is not `#ăn`.
    static func key(_ name: some StringProtocol) -> String {
        name.precomposedStringWithCanonicalMapping.lowercased().precomposedStringWithCanonicalMapping
    }
}

struct ParserLexer {
    static let maximumLineLength = 16_384
    private static let maximumTokens = 256
    private static let decimalLocale = Locale(identifier: "en_US_POSIX")
    private static let keywords: Set<String> = [
        "prev", "today", "tomorrow", "yesterday", "now", "time",
        "in", "to", "as", "of",
    ]
    private static let wordOperators: Set<String> = ["plus", "minus", "mod", "modulo"]

    private let text: String
    private let separators: NumberSeparators
    /// Reads `#tag` as part of the calculation, for `#tag total`, instead of as a note after it.
    private let readsTagTotals: Bool
    private var index: String.Index
    private var offset = 0

    init(_ text: String, separators: NumberSeparators = .periodDecimal, readsTagTotals: Bool = false) {
        self.text = text
        self.separators = separators
        self.readsTagTotals = readsTagTotals
        index = text.startIndex
    }

    mutating func scan() -> (lexemes: [ParserLexeme], diagnostic: Diagnostic?) {
        var lexemes: [ParserLexeme] = []
        while let character = current {
            if character.isWhitespace {
                advance()
                continue
            }

            let start = index
            let startOffset = offset
            if let tagEnd = tagEnd(at: index) {
                if readsTagTotals {
                    lexemes.append(scanTag(to: tagEnd))
                    continue
                }
                // A line that starts with a tag is a heading, like `#Dinner`.
                if !lexemes.isEmpty {
                    lexemes += scanTagsAndNotes()
                    break
                }
            }

            if character == "#" || (character == "/" && next == "/") {
                let header = character == "#" && lexemes.isEmpty && hasHeaderMarker()
                let range = SourceRange(location: startOffset, length: text[start...].utf16.count)
                lexemes.append(ParserLexeme(kind: .trivia, spelling: "", range: range,
                                           highlight: header ? .header : .comment))
                break
            }

            guard lexemes.count < Self.maximumTokens else {
                let range = SourceRange(location: offset, length: character.utf16.count)
                return (lexemes, Diagnostic(message: "This line has too many tokens.", range: range))
            }

            let kind: ParserLexeme.Kind
            let highlight: Token.Kind
            switch character {
            case let digit where Self.isDigit(digit):
                if hasISODatePrefix() {
                    for _ in 0..<10 { advance() }
                    kind = .date
                    highlight = .date
                } else {
                    (kind, highlight) = scanNumber(from: start)
                }
            case "." where separators == .periodDecimal && Self.isDigit(next):
                (kind, highlight) = scanNumber(from: start)
            case let sign where (sign == "x" || sign == "X") && isTimesSign(after: lexemes.last):
                // `32,3x2` and `2x3`: an x glued between two numbers multiplies them.
                advance()
                kind = .punctuation
                highlight = .operator
            case let letter where Self.isWordStart(letter):
                advance()
                while let character = current, Self.isWordStart(character) || Self.isDigit(character) {
                    advance()
                }
                let word = text[start..<index].lowercased()
                kind = .word
                if Self.keywords.contains(word) {
                    highlight = .keyword
                } else if Self.wordOperators.contains(word) {
                    highlight = .operator
                } else {
                    highlight = .identifier
                }
            case "+", "-", "−", "*", "×", "/", "÷", "^", "%", "=":
                advance()
                kind = .punctuation
                highlight = .operator
            case "₫":
                // The dong sign reads like the word `vnd`, before or after an amount: `50.000₫`, `₫50.000`.
                advance()
                kind = .word
                highlight = .identifier
            case "(", ")", ":":
                advance()
                kind = .punctuation
                highlight = .delimiter
            case "$" where StockTicker.scan(text[start...]) != nil:
                let (ticker, length) = StockTicker.scan(text[start...])!
                for _ in 0..<length { advance() }
                kind = .ticker(ticker)
                highlight = .currency
            default:
                advance()
                kind = .invalid("Unexpected character.")
                highlight = .invalid
            }

            let range = SourceRange(location: startOffset, length: offset - startOffset)
            lexemes.append(ParserLexeme(kind: kind, spelling: String(text[start..<index]), range: range,
                                       highlight: highlight))
        }
        return (lexemes, nil)
    }

    private var current: Character? {
        index == text.endIndex ? nil : text[index]
    }

    private var next: Character? {
        guard index != text.endIndex else { return nil }
        let following = text.index(after: index)
        return following == text.endIndex ? nil : text[following]
    }

    private mutating func advance() {
        guard let character = current else { return }
        offset += character.utf16.count
        text.formIndex(after: &index)
    }

    private mutating func scanTag(to end: String.Index) -> ParserLexeme {
        let start = index
        let startOffset = offset
        while index < end { advance() }
        return ParserLexeme(
            kind: .tag(TagName.key(text[start..<end].dropFirst())), spelling: String(text[start..<end]),
            range: SourceRange(location: startOffset, length: offset - startOffset), highlight: .tag
        )
    }

    /// Everything from the first tag after a line's content: tags, with any other text as comments.
    /// A `//` or a plain `#` comments out the rest.
    private mutating func scanTagsAndNotes() -> [ParserLexeme] {
        var lexemes: [ParserLexeme] = []
        var note: (start: Int, end: Int)?
        func noteLexeme() -> [ParserLexeme] {
            guard let note else { return [] }
            return [ParserLexeme(kind: .trivia, spelling: "", range: SourceRange(location: note.start, length: note.end - note.start),
                                 highlight: .comment)]
        }
        while let character = current {
            if let end = tagEnd(at: index) {
                lexemes += noteLexeme()
                note = nil
                lexemes.append(scanTag(to: end))
            } else if character == "#" || (character == "/" && next == "/") {
                lexemes += noteLexeme()
                note = (offset, offset + text[index...].utf16.count)
                break
            } else {
                let start = offset
                advance()
                if !character.isWhitespace { note = (note?.start ?? start, offset) }
            }
        }
        return lexemes + noteLexeme()
    }

    /// The end of a tag that starts here: `#` and a letter, then letters, digits, `_` or `-`.
    private func tagEnd(at start: String.Index) -> String.Index? {
        guard text[start] == "#" else { return nil }
        let name = text[text.index(after: start)...]
        guard name.first?.isLetter == true else { return nil }
        return name.firstIndex { !($0.isLetter || Self.isDigit($0) || $0 == "_" || $0 == "-") } ?? text.endIndex
    }

    private func hasHeaderMarker() -> Bool {
        let remainder = text[index...].drop(while: { $0 == "#" })
        let markerLength = text.distance(from: index, to: remainder.startIndex)
        return markerLength <= 6 && remainder.first?.isWhitespace == true
            && remainder.contains(where: { !$0.isWhitespace })
    }

    private func hasISODatePrefix() -> Bool {
        let prefix = text[index...].prefix(11)
        guard prefix.count >= 10 else { return false }
        for (position, character) in prefix.enumerated() {
            switch position {
            case 4, 7:
                guard character == "-" else { return false }
            case 10:
                return !Self.isDigit(character) && !Self.isWordStart(character)
            default:
                guard Self.isDigit(character) else { return false }
            }
        }
        return true
    }

    private func isTimesSign(after previous: ParserLexeme?) -> Bool {
        guard let previous, case .number = previous.kind, previous.end == offset else { return false }
        return Self.isDigit(next)
    }

    private mutating func scanNumber(from start: String.Index) -> (ParserLexeme.Kind, Token.Kind) {
        let grouping = separators.grouping
        let decimal = separators.decimal
        let firstGroup = scanDigits()
        var validGrouping = true
        // A comma-decimal locale only groups with a period that is followed by a digit,
        // so a sentence such as `1. Item` keeps its full stop.
        if current == grouping, separators == .periodDecimal || Self.isDigit(next) {
            validGrouping = (1...3).contains(firstGroup)
            while current == grouping, separators == .periodDecimal || Self.isDigit(next) {
                advance()
                if scanDigits() != 3 { validGrouping = false }
            }
        }

        if current == decimal, separators == .periodDecimal || Self.isDigit(next) {
            advance()
            _ = scanDigits()
        }

        let endOfDigits = index
        var scale = NumberScale.unscaled
        // `640k`, `640K`, and `200M` scale a number. Kelvin is spelled `kelvin`, `°K`, or a `to K` target.
        if let suffix = current, suffix == "k" || suffix == "K" || suffix == "M",
           next.map({ !Self.isWordStart($0) && !Self.isDigit($0) }) ?? true {
            scale = suffix == "M" ? .million : .thousand
            advance()
        }

        guard validGrouping else {
            let name = grouping == "," ? "comma" : "period"
            return (.invalid("Use groups of three digits after a \(name)."), .invalid)
        }
        let digits = String(text[start..<endOfDigits].compactMap { character -> Character? in
            if character == grouping { return nil }
            return character == decimal ? "." : character
        })
        guard let decimal = Decimal(string: digits, locale: Self.decimalLocale), !decimal.isNaN else {
            return (.invalid("This number is out of range."), .invalid)
        }
        return (.number(decimal, scale), .number)
    }

    private mutating func scanDigits() -> Int {
        var count = 0
        while Self.isDigit(current) {
            advance()
            count += 1
        }
        return count
    }

    private static func isDigit(_ character: Character?) -> Bool {
        guard let ascii = character?.asciiValue else { return false }
        return (48...57).contains(ascii)
    }

    private static func isWordStart(_ character: Character) -> Bool {
        character.isLetter || character == "_" || character == "°"
    }
}

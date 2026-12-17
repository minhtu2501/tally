import Foundation

struct ParserLexeme {
    enum Kind {
        case number(Decimal, NumberScale)
        case date
        case word
        case punctuation
        case trivia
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

    var isWord: Bool {
        if case .word = kind { return true }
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
    private var index: String.Index
    private var offset = 0

    init(_ text: String, separators: NumberSeparators = .periodDecimal) {
        self.text = text
        self.separators = separators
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

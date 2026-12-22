import Foundation

/// `line3` in a calculation: the result of the note's third line. A variable the user assigned with
/// the same name anywhere in the note wins. Leading zeros mean the same line, so a reference can avoid
/// such a variable (`line03`), and `line0` is a reference whose line was deleted.
public struct LineReference: Equatable, Sendable {
    /// The one-based line number, or 0 for a deleted line.
    public let target: Int
    /// Line-local UTF-16 coordinates.
    public let range: SourceRange

    public init(target: Int, range: SourceRange) {
        self.target = target
        self.range = range
    }

    /// The line number in a word such as `line3`, or nil for any other word.
    static func target(of word: String) -> Int? {
        guard word.hasPrefix("line") else { return nil }
        let digits = word.utf8.dropFirst(4)
        guard (1...9).contains(digits.count), digits.allSatisfy({ (48...57).contains($0) }) else { return nil }
        return Int(word.dropFirst(4))
    }

    /// Why a reference on `line` (one-based) to a line without a usable value shows nothing.
    public func emptyReason(on line: Int) -> String {
        if target == 0 { return "The line this used was deleted." }
        if target >= line { return "Results can be reused on the lines below them." }
        return "Line \(target) has no result."
    }

    /// How to write a reference to a one-based line in this note.
    public static func name(forLine line: Int, in text: String) -> String {
        name(for: line, avoiding: LineReferenceScan(text: text as NSString).assignedNames)
    }

    /// The one-based line that contains a UTF-16 offset.
    public static func lineNumber(at offset: Int, in text: NSString) -> Int {
        LineBreaks.count(in: text, NSRange(location: 0, length: offset)) + 1
    }

    /// The line that contains a UTF-16 offset, with its line break, as `SourceLine.split` divides the text.
    /// Looks only at that line, so it is cheap to call while text is laid out.
    public static func lineRange(at offset: Int, in text: NSString) -> NSRange {
        LineBreaks.lineRange(at: offset, in: text)
    }

    /// The lines that hold `range`, with their line breaks; a range ending right after a line break doesn't
    /// take in the line after it.
    public static func lineRange(covering range: NSRange, in text: NSString) -> NSRange {
        let first = lineRange(at: range.location, in: text)
        let last = range.length > 0 ? lineRange(at: NSMaxRange(range) - 1, in: text) : first
        return NSUnionRange(first, last)
    }

    /// The same line without its line break.
    public static func lineContents(at offset: Int, in text: NSString) -> NSRange {
        let line = lineRange(at: offset, in: text)
        var end = NSMaxRange(line)
        while end > line.location, LineBreaks.isBreak(text.character(at: end - 1)) { end -= 1 }
        return NSRange(location: line.location, length: end - line.location)
    }

    /// Whether a line starts at a UTF-16 offset; also true at the end of a text that ends with a line break.
    /// Looks at two characters only.
    public static func isLineStart(_ offset: Int, in text: NSString) -> Bool {
        LineBreaks.isLineStart(offset, in: text)
    }

    /// The UTF-16 offset where every line starts. `lineN` is the line at index N - 1.
    public static func lineStarts(in text: NSString) -> [Int] {
        LineBreaks.lineStarts(in: text)
    }

    static func name(for target: Int, avoiding names: Set<String>) -> String {
        var digits = String(target)
        while names.contains("line" + digits) { digits = "0" + digits }
        return "line" + digits
    }
}

/// Finds the references in a whole note without evaluating it. Only lines that mention one are parsed.
struct LineReferenceScan {
    /// Document ranges with their targets, in order.
    private(set) var references: [(range: NSRange, target: Int)] = []
    /// Names such as `line3` that the user assigned.
    private(set) var assignedNames: Set<String> = []

    init(text: NSString) {
        let parser = TallyParser()
        var found: [(range: NSRange, target: Int, name: String)] = []
        var position = 0
        while position < text.length {
            let match = text.range(of: "line", options: .literal, range: NSRange(location: position, length: text.length - position))
            guard match.location != NSNotFound else { break }
            position = NSMaxRange(match)
            guard position < text.length, (48...57).contains(text.character(at: position)) else { continue }
            var start = match.location
            while start > 0, !LineBreaks.isBreak(text.character(at: start - 1)) { start -= 1 }
            while position < text.length, !LineBreaks.isBreak(text.character(at: position)) { position += 1 }
            let line = text.substring(with: NSRange(location: start, length: position - start))
            let parsed = parser.parse(SourceLine(number: 0, utf16Offset: 0, text: line))
            if let name = parsed.assignedName, LineReference.target(of: name) != nil { assignedNames.insert(name) }
            for reference in parsed.references {
                let range = NSRange(location: start + reference.range.location, length: reference.range.length)
                found.append((range, reference.target, text.substring(with: range)))
            }
        }
        references = found.filter { !assignedNames.contains($0.name) }.map { ($0.range, $0.target) }
    }
}

/// The line breaks `SourceLine.split` uses, in UTF-16.
enum LineBreaks {
    static func isBreak(_ unit: unichar) -> Bool {
        (0x0A...0x0D).contains(unit) || unit == 0x85 || unit == 0x2028 || unit == 0x2029
    }

    static func count(in text: NSString, _ range: NSRange) -> Int {
        guard range.length > 0 else { return 0 }
        var units = [unichar](repeating: 0, count: range.length)
        text.getCharacters(&units, range: range)
        var count = 0
        var previous: unichar = 0
        for unit in units {
            if isBreak(unit), !(unit == 0x0A && previous == 0x0D) { count += 1 }
            previous = unit
        }
        return count
    }

    static func isLineStart(_ offset: Int, in text: NSString) -> Bool {
        guard offset > 0 else { return offset == 0 }
        guard offset <= text.length, isBreak(text.character(at: offset - 1)) else { return false }
        // Between the CR and the LF of a CRLF is inside the line break.
        return !(offset < text.length && text.character(at: offset - 1) == 0x0D && text.character(at: offset) == 0x0A)
    }

    static func lineRange(at offset: Int, in text: NSString) -> NSRange {
        let length = text.length
        var start = min(max(0, offset), length)
        // The LF of a CRLF ends the same line as its CR.
        if start > 0, start < length, text.character(at: start) == 0x0A, text.character(at: start - 1) == 0x0D { start -= 1 }
        while start > 0, !isBreak(text.character(at: start - 1)) { start -= 1 }
        var end = start
        while end < length, !isBreak(text.character(at: end)) { end += 1 }
        if end < length {
            end += text.character(at: end) == 0x0D && end + 1 < length && text.character(at: end + 1) == 0x0A ? 2 : 1
        }
        return NSRange(location: start, length: end - start)
    }

    static func lineStarts(in text: NSString) -> [Int] {
        var units = [unichar](repeating: 0, count: text.length)
        text.getCharacters(&units, range: NSRange(location: 0, length: units.count))
        var starts = [0]
        var previous: unichar = 0
        for (index, unit) in units.enumerated() {
            if isBreak(unit) {
                // The second half of CRLF moves the line start instead of adding a line.
                if unit == 0x0A, previous == 0x0D { starts.removeLast() }
                starts.append(index + 1)
            }
            previous = unit
        }
        return starts
    }
}

/// Keeps a note's references on their lines while its text is edited.
///
/// Create it with the text before an edit, report each edit in order, then apply `changes`.
public struct LineReferenceTracker {
    private struct Item {
        var range: NSRange
        let original: Int
        /// The zero-based line, or nil once it is deleted.
        var line: Int?
    }

    private var items: [Item]
    private let assignedNames: Set<String>

    /// Returns nil when the note has no references to keep.
    public init?(text: NSString) {
        let scan = LineReferenceScan(text: text)
        assignedNames = scan.assignedNames
        items = scan.references.filter { $0.target > 0 }.map { Item(range: $0.range, original: $0.target, line: $0.target - 1) }
        if items.isEmpty { return nil }
    }

    /// Whether replacing `range` can move lines, so references may need new numbers.
    public static func movesLines(replacing range: NSRange, in text: NSString, with inserted: NSString) -> Bool {
        LineBreaks.count(in: text, range) > 0 || LineBreaks.count(in: inserted, NSRange(location: 0, length: inserted.length)) > 0
    }

    /// Follows one edit that replaced `range` of `old` with `inserted`, giving `new`.
    public mutating func follow(replacing range: NSRange, in old: NSString, with inserted: NSString, giving new: NSString) {
        let delta = inserted.length - range.length
        items = items.compactMap { item in
            var item = item
            if NSMaxRange(item.range) <= range.location {
                if NSMaxRange(item.range) == range.location, Self.isWordPart(new, at: range.location) { return nil }
            } else if item.range.location >= NSMaxRange(range) {
                item.range.location += delta
                if item.range.location == range.location + inserted.length, Self.isWordPart(new, at: item.range.location - 1) { return nil }
            } else {
                return nil
            }
            return item
        }

        let removedBreaks = LineBreaks.count(in: old, range)
        let insertedBreaks = LineBreaks.count(in: inserted, NSRange(location: 0, length: inserted.length))
        guard !items.isEmpty, removedBreaks > 0 || insertedBreaks > 0 else { return }
        let first = LineBreaks.count(in: old, NSRange(location: 0, length: range.location))
        let last = first + removedBreaks
        let lineCount = last + LineBreaks.count(in: old, NSRange(location: NSMaxRange(range), length: old.length - NSMaxRange(range))) + 1
        // What survives of the first and last edited lines, outside the replaced range.
        let keepsStart = !Self.isBlank(old, from: range.location, by: -1)
        let keepsEnd = !Self.isBlank(old, from: NSMaxRange(range), by: 1)

        for index in items.indices {
            guard let line = items[index].line, line < lineCount else { continue }
            items[index].line = if line < first {
                line
            } else if line > last {
                line + insertedBreaks - removedBreaks
            } else if first == last {
                // Return before a line's content moves the content, and the reference with it.
                keepsEnd && !keepsStart ? line + insertedBreaks : line
            } else if line == first {
                keepsStart ? line : nil
            } else if line == last, keepsEnd, insertedBreaks > 0 || !keepsStart {
                first + insertedBreaks
            } else {
                nil
            }
        }
    }

    /// Replacements, in text order, that give every reference its line's current number.
    public var changes: [(range: NSRange, text: String)] {
        items.compactMap { item in
            let target = item.line.map { $0 + 1 } ?? 0
            return target == item.original ? nil : (item.range, LineReference.name(for: target, avoiding: assignedNames))
        }
    }

    private static func isWordPart(_ text: NSString, at index: Int) -> Bool {
        guard index >= 0, index < text.length else { return false }
        let unit = text.character(at: index)
        guard let scalar = Unicode.Scalar(unit) else { return true }
        return unit == 0x5F || CharacterSet.alphanumerics.contains(scalar)
    }

    private static func isBlank(_ text: NSString, from offset: Int, by step: Int) -> Bool {
        var index = step > 0 ? offset : offset - 1
        while index >= 0, index < text.length {
            let unit = text.character(at: index)
            if LineBreaks.isBreak(unit) { return true }
            guard let scalar = Unicode.Scalar(unit), CharacterSet.whitespaces.contains(scalar) else { return false }
            index += step
        }
        return true
    }
}

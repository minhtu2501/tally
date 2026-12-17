/// A half-open UTF-16 span, measured from the start of its containing text.
public struct SourceRange: Equatable, Sendable {
    public let location: Int
    public let length: Int

    public init(location: Int, length: Int) {
        self.location = location
        self.length = length
    }
}

/// One physical line without its terminator.
public struct SourceLine: Equatable, Sendable {
    /// The zero-based index in the document.
    public let number: Int
    /// The offset of the first UTF-16 code unit in the document.
    public let utf16Offset: Int
    public let text: String

    public init(number: Int, utf16Offset: Int, text: String) {
        self.number = number
        self.utf16Offset = utf16Offset
        self.text = text
    }

    /// Translates a valid line-local span to the same span in the document.
    public func documentRange(for range: SourceRange) -> SourceRange {
        SourceRange(location: utf16Offset + range.location, length: range.length)
    }

    /// Preserves every line, including the final empty line after a terminator.
    /// Swift newline characters include CRLF as a single terminator.
    public static func split(_ document: String) -> [SourceLine] {
        var lines: [SourceLine] = []
        var start = document.startIndex
        var offset = 0

        for index in document.indices where document[index].isNewline {
            let text = document[start..<index]
            lines.append(SourceLine(number: lines.count, utf16Offset: offset, text: String(text)))
            let next = document.index(after: index)
            offset += document[start..<next].utf16.count
            start = next
        }

        lines.append(SourceLine(number: lines.count, utf16Offset: offset, text: String(document[start...])))
        return lines
    }
}

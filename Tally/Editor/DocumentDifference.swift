import Foundation
import TallyEngine

/// How a note's text differs from another version of it, for replacing as little as possible.
enum DocumentDifference {
    /// Edits that moved lines also renumber the references to them, anywhere in the note. Returns those
    /// changes when the lines otherwise match, leaving one block of changed lines for the caller.
    static func renumberedReferences(from current: NSString, to target: NSString) -> [(range: NSRange, text: String)] {
        guard hasReference(current), hasReference(target) else { return [] }
        let old = lines(of: current), new = lines(of: target)
        let shorter = min(old.count, new.count)
        var prefix = 0
        while prefix < shorter, old[prefix].masked == new[prefix].masked { prefix += 1 }
        var suffix = 0
        while suffix < shorter - prefix, old[old.count - 1 - suffix].masked == new[new.count - 1 - suffix].masked { suffix += 1 }

        var changes: [(range: NSRange, text: String)] = []
        func compare(_ oldLine: Line, _ newLine: Line) {
            for (before, after) in zip(oldLine.references, newLine.references) {
                let text = target.substring(with: after)
                if current.substring(with: before) != text { changes.append((before, text)) }
            }
        }
        for index in 0..<prefix { compare(old[index], new[index]) }
        for index in (0..<suffix).reversed() { compare(old[old.count - 1 - index], new[new.count - 1 - index]) }
        return changes
    }

    /// How far left a pure insertion or deletion can move, without changing its effect, to sit at the caret.
    static func slide(from oldRange: NSRange, in current: NSString, to newRange: NSRange, in target: NSString, caret: Int) -> Int {
        let (range, text) = oldRange.length == 0 ? (newRange, target) : (oldRange, current)
        guard oldRange.length == 0 || newRange.length == 0 else { return 0 }
        let distance = (oldRange.length == 0 ? oldRange.location : NSMaxRange(oldRange)) - caret
        guard distance > 0, distance <= range.location else { return 0 }
        for step in 1...distance
        where text.character(at: range.location - step) != text.character(at: NSMaxRange(range) - step) { return 0 }
        return distance
    }

    private struct Line {
        let masked: String
        let references: [NSRange]
    }

    private static let pattern = try! NSRegularExpression(pattern: "line[0-9]+")

    private static func hasReference(_ text: NSString) -> Bool {
        text.range(of: "line[0-9]", options: .regularExpression).location != NSNotFound
    }

    private static func lines(of text: NSString) -> [Line] {
        var lines: [Line] = []
        var start = 0
        while start < text.length {
            let range = LineReference.lineRange(at: start, in: text)
            let line = text.substring(with: range)
            if line.utf8.contains(UInt8(ascii: "l")) {
                let matches = pattern.matches(in: line, range: NSRange(location: 0, length: range.length)).map(\.range)
                let masked = matches.isEmpty ? line : pattern.stringByReplacingMatches(
                    in: line, range: NSRange(location: 0, length: range.length), withTemplate: "line0"
                )
                lines.append(Line(masked: masked, references: matches.map {
                    NSRange(location: $0.location + start, length: $0.length)
                }))
            } else {
                lines.append(Line(masked: line, references: []))
            }
            start = NSMaxRange(range)
        }
        return lines
    }
}

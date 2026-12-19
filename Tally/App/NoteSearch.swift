import Foundation
import Observation
import TallyEngine

/// A lightweight, immutable snapshot of one notepad for off-main-actor search.
struct NoteSearchDocument: Equatable, Sendable {
    let id: UUID
    let title: String
    let text: String
    let modified: Date
}

/// One search match in either a notepad's title or a logical line of its body.
struct NoteSearchHit: Identifiable, Equatable, Sendable {
    enum Kind: Equatable, Sendable {
        case title(matchRange: NSRange)
        case body(
            lineNumber: Int,
            lineUTF16Offset: Int,
            matchRange: NSRange,
            preview: String,
            previewMatchRange: NSRange
        )
    }

    let noteID: UUID
    let noteTitle: String
    let titleMatchRange: NSRange?
    let query: String
    let kind: Kind

    var id: String {
        switch kind {
        case .title(let range):
            return "\(noteID.uuidString):title:\(range.location):\(range.length)"
        case .body(let lineNumber, _, let range, _, _):
            return "\(noteID.uuidString):body:\(lineNumber):\(range.location):\(range.length)"
        }
    }

    var lineNumber: Int? {
        switch kind {
        case .title: return nil
        case .body(let lineNumber, _, _, _, _): return lineNumber
        }
    }

    var documentRange: NSRange {
        switch kind {
        case .title: return NSRange(location: 0, length: 0)
        case .body(_, _, let matchRange, _, _): return matchRange
        }
    }

    var isTitleOnly: Bool {
        if case .title = kind { return true }
        return false
    }
}

struct NoteSearchResults: Equatable, Sendable {
    static let empty = NoteSearchResults(query: "", hits: [], matchingNoteCount: 0, totalMatchCount: 0, isTruncated: false)

    let query: String
    let hits: [NoteSearchHit]
    let matchingNoteCount: Int
    let totalMatchCount: Int
    let isTruncated: Bool
}

enum NoteSearchValidation: Equatable, Sendable {
    case valid(noteID: UUID, range: NSRange, highlight: Bool)
    case deleted
    case modified
}

/// Literal, case-insensitive Unicode substring matcher that preserves diacritics,
/// honors canonical equivalence, and never splits composed character sequences.
enum NoteSearchMatcher {
    static func normalizedQuery(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func canonicalFolded(_ string: String) -> String {
        string
            .precomposedStringWithCanonicalMapping
            .folding(options: [.caseInsensitive], locale: nil)
            .precomposedStringWithCanonicalMapping
    }

    static func allMatches(
        of needle: String,
        in text: NSString,
        range: NSRange? = nil,
        limit: Int? = nil
    ) -> [NSRange] {
        guard !needle.isEmpty, text.length > 0 else { return [] }
        let whole = NSRange(location: 0, length: text.length)
        let bounds = range.map { NSIntersectionRange($0, whole) } ?? whole
        guard bounds.length > 0 else { return [] }

        let canonicalNeedle = canonicalFolded(needle)
        var matches: [NSRange] = []
        var cursor = bounds.location
        let end = NSMaxRange(bounds)

        while cursor < end {
            let remaining = NSRange(location: cursor, length: end - cursor)
            let candidate = text.range(of: needle, options: [.caseInsensitive], range: remaining, locale: nil)
            guard candidate.location != NSNotFound else { break }
            guard candidate.length > 0 else { break }

            let composed = text.rangeOfComposedCharacterSequences(for: candidate)
            if composed == candidate,
               canonicalFolded(text.substring(with: candidate)) == canonicalNeedle {
                matches.append(candidate)
                if let limit, matches.count >= limit { break }
                cursor = NSMaxRange(candidate)
            } else {
                // Reject partial grapheme matches or diacritic-absorbing candidates (e.g. "ê" inside
                // NFD "e\u{0302}\u{0301}" or a component emoji inside a ZWJ sequence) and advance past
                // the first composed character sequence of the rejected candidate.
                let firstGrapheme = text.rangeOfComposedCharacterSequence(at: candidate.location)
                cursor = max(NSMaxRange(firstGrapheme), cursor + 1)
            }
        }
        return matches
    }

    static func firstMatch(of needle: String, in text: NSString, range: NSRange? = nil) -> NSRange? {
        allMatches(of: needle, in: text, range: range, limit: 1).first
    }

    static func matchesEntirely(_ text: NSString, range: NSRange, query: String) -> Bool {
        let needle = normalizedQuery(query)
        guard !needle.isEmpty, range.location >= 0, range.length > 0, NSMaxRange(range) <= text.length else {
            return false
        }
        guard text.rangeOfComposedCharacterSequences(for: range) == range else {
            return false
        }
        return canonicalFolded(text.substring(with: range)) == canonicalFolded(needle)
    }
}

enum NoteSearchEngine {
    static let defaultMaxResults = 500
    static let defaultPreviewMaxLength = 96

    static func search(
        query: String,
        in documents: [NoteSearchDocument],
        maxResults: Int? = nil
    ) -> NoteSearchResults {
        let needle = NoteSearchMatcher.normalizedQuery(query)
        guard !needle.isEmpty else { return .empty }
        guard !needle.contains(where: \.isNewline) else {
            return NoteSearchResults(query: needle, hits: [], matchingNoteCount: 0, totalMatchCount: 0, isTruncated: false)
        }

        let ordered = documents.sorted {
            NoteLibrary.isMoreRecent(($0.id, $0.modified), ($1.id, $1.modified))
        }

        var titleMatched: [(document: NoteSearchDocument, titleMatch: NSRange)] = []
        var bodyOnlyCandidates: [NoteSearchDocument] = []
        titleMatched.reserveCapacity(min(ordered.count, 16))
        bodyOnlyCandidates.reserveCapacity(ordered.count)

        for document in ordered {
            if let titleMatch = NoteSearchMatcher.firstMatch(of: needle, in: document.title as NSString) {
                titleMatched.append((document, titleMatch))
            } else {
                bodyOnlyCandidates.append(document)
            }
        }

        var hits: [NoteSearchHit] = []
        var matchingNoteCount = 0
        var totalMatchCount = 0
        var isTruncated = false

        func process(_ document: NoteSearchDocument, titleMatch: NSRange?) {
            let nsText = document.text as NSString
            let hasPotentialBodyMatch = nsText.length > 0 && nsText.range(
                of: needle,
                options: [.caseInsensitive],
                range: NSRange(location: 0, length: nsText.length),
                locale: nil
            ).location != NSNotFound

            var bodyHitCount = 0
            if hasPotentialBodyMatch {
                let starts = LineReference.lineStarts(in: nsText)
                let matches = NoteSearchMatcher.allMatches(of: needle, in: nsText)
                var cachedLineIndex = -1
                var cachedLineStart = 0
                var cachedLineEnd = 0
                var cachedLineText: NSString = ""

                for matchRange in matches {
                    let lineIndex = starts.firstIndex(atLeast: matchRange.location + 1) - 1
                    guard lineIndex >= 0, lineIndex < starts.count else { continue }
                    let lineStart = starts[lineIndex]
                    let lineEnd = lineContentEnd(forLine: lineIndex, starts: starts, in: nsText)
                    guard matchRange.location >= lineStart, NSMaxRange(matchRange) <= lineEnd else { continue }

                    bodyHitCount += 1
                    totalMatchCount += 1

                    if let maxResults, hits.count >= maxResults {
                        isTruncated = true
                        continue
                    }

                    if lineIndex != cachedLineIndex {
                        cachedLineIndex = lineIndex
                        cachedLineStart = lineStart
                        cachedLineEnd = lineEnd
                        cachedLineText = nsText.substring(with: NSRange(location: lineStart, length: lineEnd - lineStart)) as NSString
                    }

                    let localRange = NSRange(location: matchRange.location - cachedLineStart, length: matchRange.length)
                    let (preview, previewRange) = makePreview(line: cachedLineText, matchRange: localRange)
                    hits.append(NoteSearchHit(
                        noteID: document.id,
                        noteTitle: document.title,
                        titleMatchRange: titleMatch,
                        query: needle,
                        kind: .body(
                            lineNumber: lineIndex + 1,
                            lineUTF16Offset: cachedLineStart,
                            matchRange: matchRange,
                            preview: preview,
                            previewMatchRange: previewRange
                        )
                    ))
                }
            }

            if bodyHitCount > 0 {
                matchingNoteCount += 1
            } else if let titleMatch {
                matchingNoteCount += 1
                totalMatchCount += 1
                if let maxResults, hits.count >= maxResults {
                    isTruncated = true
                } else {
                    hits.append(NoteSearchHit(
                        noteID: document.id,
                        noteTitle: document.title,
                        titleMatchRange: titleMatch,
                        query: needle,
                        kind: .title(matchRange: titleMatch)
                    ))
                }
            }
        }

        for item in titleMatched {
            if Task.isCancelled { break }
            process(item.document, titleMatch: item.titleMatch)
        }
        for document in bodyOnlyCandidates {
            if Task.isCancelled { break }
            process(document, titleMatch: nil)
        }

        return NoteSearchResults(
            query: needle,
            hits: hits,
            matchingNoteCount: matchingNoteCount,
            totalMatchCount: totalMatchCount,
            isTruncated: isTruncated
        )
    }

    @MainActor
    static func search(
        query: String,
        in library: NoteLibrary,
        maxResults: Int? = nil
    ) -> NoteSearchResults {
        let documents = library.notes.map {
            NoteSearchDocument(id: $0.id, title: $0.title, text: $0.text, modified: $0.modified)
        }
        return search(query: query, in: documents, maxResults: maxResults)
    }

    @MainActor
    static func revalidate(_ hit: NoteSearchHit, in library: NoteLibrary) -> NoteSearchValidation {
        guard let note = library.notes.first(where: { $0.id == hit.noteID }) else {
            return .deleted
        }

        switch hit.kind {
        case .title(let matchRange):
            let nsTitle = note.title as NSString
            guard NoteSearchMatcher.matchesEntirely(nsTitle, range: matchRange, query: hit.query) else {
                return .modified
            }
            return .valid(noteID: note.id, range: NSRange(location: 0, length: 0), highlight: false)

        case .body(let lineNumber, let expectedLineOffset, let matchRange, _, _):
            let nsText = note.text as NSString
            guard lineNumber >= 1, NoteSearchMatcher.matchesEntirely(nsText, range: matchRange, query: hit.query) else {
                return .modified
            }
            let starts = LineReference.lineStarts(in: nsText)
            let lineIndex = lineNumber - 1
            guard lineIndex < starts.count else { return .modified }
            let lineStart = starts[lineIndex]
            let lineEnd = lineContentEnd(forLine: lineIndex, starts: starts, in: nsText)
            guard lineStart == expectedLineOffset,
                  matchRange.location >= lineStart,
                  NSMaxRange(matchRange) <= lineEnd else {
                return .modified
            }
            return .valid(noteID: note.id, range: matchRange, highlight: true)
        }
    }

    static func makePreview(
        line: NSString,
        matchRange: NSRange,
        maxLength: Int = defaultPreviewMaxLength
    ) -> (preview: String, matchRange: NSRange) {
        let length = line.length
        guard length > 0 else { return ("", NSRange(location: 0, length: 0)) }

        let safeStart = max(0, min(matchRange.location, length))
        let safeEnd = max(safeStart, min(NSMaxRange(matchRange), length))
        let safeMatch = NSRange(location: safeStart, length: safeEnd - safeStart)

        var trimStart = 0
        while trimStart < safeMatch.location, isHorizontalSpace(line.character(at: trimStart)) {
            trimStart += 1
        }
        var trimEnd = length
        while trimEnd > NSMaxRange(safeMatch), isHorizontalSpace(line.character(at: trimEnd - 1)) {
            trimEnd -= 1
        }

        let trimmedLength = trimEnd - trimStart
        if trimmedLength <= maxLength {
            let raw = line.substring(with: NSRange(location: trimStart, length: trimmedLength))
            let preview = raw.replacingOccurrences(of: "\t", with: " ")
            return (preview, NSRange(location: safeMatch.location - trimStart, length: safeMatch.length))
        }

        let remaining = max(0, maxLength - safeMatch.length)
        let leadBudget = min(remaining / 3, 28)
        var winStart = max(trimStart, safeMatch.location - leadBudget)
        var winEnd = min(trimEnd, max(NSMaxRange(safeMatch), winStart + maxLength))
        if winEnd == trimEnd {
            winStart = max(trimStart, winEnd - maxLength)
        }

        // Snap to composed character boundaries so emoji and combining marks are never split.
        if winStart > trimStart, winStart < length {
            winStart = min(safeMatch.location, line.rangeOfComposedCharacterSequence(at: winStart).location)
        }
        if winEnd < trimEnd, winEnd > 0 {
            let composed = line.rangeOfComposedCharacterSequence(at: winEnd)
            if composed.location < winEnd {
                winEnd = min(trimEnd, NSMaxRange(composed))
            }
        }

        // Trim into a nearby space when possible for cleaner word boundaries.
        if winStart > trimStart {
            let limit = min(safeMatch.location, winStart + 8)
            var probe = winStart
            while probe < limit {
                if isHorizontalSpace(line.character(at: probe)) {
                    var next = probe + 1
                    while next < safeMatch.location, isHorizontalSpace(line.character(at: next)) { next += 1 }
                    winStart = next
                    break
                }
                probe += 1
            }
        }
        if winEnd < trimEnd {
            let limit = max(NSMaxRange(safeMatch), winEnd - 8)
            var probe = winEnd
            while probe > limit {
                if isHorizontalSpace(line.character(at: probe - 1)) {
                    var trimmed = probe - 1
                    while trimmed > NSMaxRange(safeMatch), isHorizontalSpace(line.character(at: trimmed - 1)) { trimmed -= 1 }
                    winEnd = trimmed
                    break
                }
                probe -= 1
            }
        }

        let needsLeadingEllipsis = winStart > trimStart
        let needsTrailingEllipsis = winEnd < trimEnd
        let body = line.substring(with: NSRange(location: winStart, length: winEnd - winStart))
            .replacingOccurrences(of: "\t", with: " ")
        let prefix = needsLeadingEllipsis ? "…" : ""
        let suffix = needsTrailingEllipsis ? "…" : ""
        let preview = prefix + body + suffix
        let previewMatch = NSRange(location: prefix.utf16.count + (safeMatch.location - winStart), length: safeMatch.length)
        return (preview, previewMatch)
    }

    private static func isHorizontalSpace(_ unit: unichar) -> Bool {
        unit == 0x20 || unit == 0x09
    }

    static func lineContentEnd(forLine index: Int, starts: [Int], in text: NSString) -> Int {
        guard index + 1 < starts.count else { return text.length }
        let nextStart = starts[index + 1]
        if nextStart >= 2,
           nextStart - 2 >= starts[index],
           text.character(at: nextStart - 1) == 0x0A,
           text.character(at: nextStart - 2) == 0x0D {
            return nextStart - 2
        }
        return max(starts[index], nextStart - 1)
    }
}

@MainActor
@Observable
final class NoteSearchModel {
    let workspace: TallyWorkspace
    var query = "" {
        didSet {
            guard query != oldValue else { return }
            staleNotice = nil
            scheduleSearch()
        }
    }

    private(set) var results: NoteSearchResults = .empty
    private(set) var selectedHitID: String?
    private(set) var staleNotice: String?
    private(set) var isSearching = false

    @ObservationIgnored var onOpenSucceeded: (() -> Void)?
    @ObservationIgnored private var searchTask: Task<Void, Never>?
    @ObservationIgnored private var searchRevision = 0
    @ObservationIgnored private var pendingSubmitRevision: Int?

    init(workspace: TallyWorkspace, onOpenSucceeded: (() -> Void)? = nil) {
        self.workspace = workspace
        self.onOpenSucceeded = onOpenSucceeded
    }

    var hasCurrentResults: Bool {
        let needle = NoteSearchMatcher.normalizedQuery(query)
        return !isSearching && results.query == needle
    }

    var selectedHit: NoteSearchHit? {
        let needle = NoteSearchMatcher.normalizedQuery(query)
        guard !needle.isEmpty, results.query == needle, !results.hits.isEmpty else { return nil }
        if let selectedHitID, let hit = results.hits.first(where: { $0.id == selectedHitID }) {
            return hit
        }
        return results.hits.first
    }

    func refreshNow() {
        searchTask?.cancel()
        searchTask = nil
        pendingSubmitRevision = nil
        searchRevision += 1
        isSearching = false
        let updated = NoteSearchEngine.search(
            query: query,
            in: workspace.library,
            maxResults: NoteSearchEngine.defaultMaxResults
        )
        applyResults(updated)
    }

    func scheduleSearch() {
        searchTask?.cancel()
        searchTask = nil
        pendingSubmitRevision = nil
        searchRevision += 1
        let revision = searchRevision
        let currentQuery = query
        let needle = NoteSearchMatcher.normalizedQuery(currentQuery)

        guard !needle.isEmpty else {
            isSearching = false
            applyResults(.empty)
            return
        }

        // Invalidate previous query's results immediately so stale hits cannot be selected or opened.
        if results.query != needle {
            results = .empty
            selectedHitID = nil
        }

        let documents = workspace.library.notes.map {
            NoteSearchDocument(id: $0.id, title: $0.title, text: $0.text, modified: $0.modified)
        }
        isSearching = true

        searchTask = Task.detached(priority: .userInitiated) { [weak self] in
            let computed = NoteSearchEngine.search(
                query: currentQuery,
                in: documents,
                maxResults: NoteSearchEngine.defaultMaxResults
            )
            guard !Task.isCancelled else { return }
            await MainActor.run { [weak self] in
                guard let self, self.searchRevision == revision else { return }
                self.isSearching = false
                self.applyResults(computed)
                if self.pendingSubmitRevision == revision {
                    self.pendingSubmitRevision = nil
                    if let hit = self.selectedHit {
                        _ = self.open(hit)
                    }
                }
            }
        }
    }

    func select(hitID: String?) {
        let needle = NoteSearchMatcher.normalizedQuery(query)
        guard !needle.isEmpty, results.query == needle else {
            selectedHitID = nil
            return
        }
        selectedHitID = hitID
    }

    func moveSelection(delta: Int) {
        let needle = NoteSearchMatcher.normalizedQuery(query)
        guard !needle.isEmpty, results.query == needle, !results.hits.isEmpty else {
            selectedHitID = nil
            return
        }
        let hits = results.hits
        let currentIndex = selectedHitID.flatMap { id in hits.firstIndex { $0.id == id } } ?? 0
        let nextIndex = max(0, min(hits.count - 1, currentIndex + delta))
        selectedHitID = hits[nextIndex].id
    }

    @discardableResult
    func open(_ hit: NoteSearchHit) -> Bool {
        let currentNeedle = NoteSearchMatcher.normalizedQuery(query)
        guard !currentNeedle.isEmpty,
              hit.query == currentNeedle,
              results.query == currentNeedle,
              results.hits.contains(where: { $0.id == hit.id }) else {
            return false
        }
        pendingSubmitRevision = nil
        switch workspace.openSearchHit(hit) {
        case .opened:
            staleNotice = nil
            cancel()
            onOpenSucceeded?()
            return true
        case .stale(.deleted):
            staleNotice = "That notepad was deleted — results updated."
            refreshNow()
            return false
        case .stale(.modified), .stale(.valid):
            staleNotice = "That notepad changed — results updated."
            refreshNow()
            return false
        }
    }

    @discardableResult
    func openSelected() -> Bool {
        let currentNeedle = NoteSearchMatcher.normalizedQuery(query)
        guard !currentNeedle.isEmpty else {
            pendingSubmitRevision = nil
            return false
        }
        if isSearching || results.query != currentNeedle {
            if !isSearching { scheduleSearch() }
            pendingSubmitRevision = searchRevision
            return false
        }
        guard let hit = selectedHit else { return false }
        return open(hit)
    }

    func cancel() {
        searchTask?.cancel()
        searchTask = nil
        searchRevision += 1
        pendingSubmitRevision = nil
        isSearching = false
    }

    private func applyResults(_ updated: NoteSearchResults) {
        results = updated
        if let selectedHitID, updated.hits.contains(where: { $0.id == selectedHitID }) {
            return
        }
        selectedHitID = updated.hits.first?.id
    }
}

import AppKit
import TallyEngine
import XCTest

@MainActor
final class NoteSearchTests: XCTestCase {
    private var root: URL!
    private var suite: String!
    private var defaults: UserDefaults!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appending(path: "NoteSearchTests-\(UUID().uuidString)")
        suite = "NoteSearchTests-\(UUID().uuidString)"
        defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: root)
        defaults.removePersistentDomain(forName: suite)
    }

    // MARK: - Literal, Case-Insensitive Unicode & Vietnamese Matching

    func testLiteralMatchingTreatsRegexCharactersLiterally() throws {
        let doc = NoteSearchDocument(
            id: UUID(),
            title: "Portfolio",
            text: "100 $FPT + 20% of (a + b)\nregex .* [1-9] ^start$ end?",
            modified: .now
        )

        for literal in ["$FPT", "20%", "(a + b)", ".*", "[1-9]", "^start$", "end?"] {
            let results = NoteSearchEngine.search(query: literal, in: [doc])
            XCTAssertEqual(results.hits.count, 1, "Expected literal match for \(literal)")
            let hit = try XCTUnwrap(results.hits.first)
            let matched = (doc.text as NSString).substring(with: hit.documentRange)
            XCTAssertEqual(matched, literal)
        }
    }

    func testVietnameseDiacriticsRemainSignificantWhileCaseIsInsensitive() throws {
        let doc = NoteSearchDocument(
            id: UUID(),
            title: "Chi tiêu tháng 3",
            text: "Ăn tối 300K #an\nTiền điện ở Đà Lạt\nđường đi 50K\nduong 10K",
            modified: .now
        )

        // Case-insensitive match with Vietnamese letters including Đ/đ, Ă/ă, Ơ/ơ, Ư/ư.
        let daLat = NoteSearchEngine.search(query: "đà lạt", in: [doc])
        XCTAssertEqual(daLat.hits.count, 1)
        let daLatHit = try XCTUnwrap(daLat.hits.first)
        XCTAssertEqual(daLatHit.lineNumber, 2)
        XCTAssertEqual((doc.text as NSString).substring(with: daLatHit.documentRange), "Đà Lạt")

        let anToi = NoteSearchEngine.search(query: "ĂN TỐI", in: [doc])
        XCTAssertEqual(anToi.hits.count, 1)
        let anToiHit = try XCTUnwrap(anToi.hits.first)
        XCTAssertEqual(anToiHit.lineNumber, 1)
        XCTAssertEqual((doc.text as NSString).substring(with: anToiHit.documentRange), "Ăn tối")

        // Diacritics stay significant: "an" matches "#an", NOT "Ăn".
        let plainAn = NoteSearchEngine.search(query: "an", in: [doc])
        XCTAssertEqual(plainAn.hits.count, 1)
        let plainAnHit = try XCTUnwrap(plainAn.hits.first)
        XCTAssertEqual(plainAnHit.lineNumber, 1)
        XCTAssertEqual((doc.text as NSString).substring(with: plainAnHit.documentRange), "an")

        // "duong" matches "duong", NOT "đường".
        let plainDuong = NoteSearchEngine.search(query: "duong", in: [doc])
        XCTAssertEqual(plainDuong.hits.count, 1)
        let plainDuongHit = try XCTUnwrap(plainDuong.hits.first)
        XCTAssertEqual(plainDuongHit.lineNumber, 4)
        XCTAssertEqual((doc.text as NSString).substring(with: plainDuongHit.documentRange), "duong")

        // "tien" does NOT match "Tiền".
        XCTAssertTrue(NoteSearchEngine.search(query: "tien", in: [doc]).hits.isEmpty)
        // "di" does NOT match "đi".
        XCTAssertTrue(NoteSearchEngine.search(query: "di", in: [doc]).hits.isEmpty)
        // "d" matches "duong" on line 4, NOT "đường" or "Đà" or "điện".
        let plainD = NoteSearchEngine.search(query: "d", in: [doc])
        XCTAssertEqual(plainD.hits.map(\.lineNumber), [4])
    }

    func testCanonicallyEquivalentSpellingsMatchAndPreserveUTF16Ranges() throws {
        // NFD spellings inside the document:
        // "tie\u{0302}\u{0300}n" == "tiền"
        // "e\u{0323}\u{0302}" and "e\u{0302}\u{0323}" == "ệ"
        // "a\u{0306}n" == "ăn"
        let nfdLine1 = "tie\u{0302}\u{0300}n cafe\u{0301}"
        let nfdLine2 = "đi\u{0065}\u{0323}\u{0302}n vs đi\u{0065}\u{0302}\u{0323}n vs điện"
        let nfdLine3 = "a\u{0306}n trưa"
        let text = "\(nfdLine1)\n\(nfdLine2)\n\(nfdLine3)"
        let doc = NoteSearchDocument(id: UUID(), title: "Ho\u{0300}a đơn", text: text, modified: .now)
        let nsText = text as NSString

        // NFC query matches NFD body text and returns the exact NFD UTF-16 range.
        let tien = NoteSearchEngine.search(query: "TIỀN", in: [doc])
        XCTAssertEqual(tien.hits.count, 1)
        let tienHit = try XCTUnwrap(tien.hits.first)
        XCTAssertEqual(tienHit.lineNumber, 1)
        XCTAssertEqual(tienHit.documentRange, NSRange(location: 0, length: "tie\u{0302}\u{0300}n".utf16.count))
        XCTAssertEqual(nsText.substring(with: tienHit.documentRange), "tie\u{0302}\u{0300}n")

        // NFC query matches all 3 canonically equivalent spellings of "điện" on line 2.
        let dien = NoteSearchEngine.search(query: "ĐIỆN", in: [doc])
        XCTAssertEqual(dien.hits.count, 3)
        XCTAssertEqual(dien.hits.map(\.lineNumber), [2, 2, 2])
        let matchedSpellings = dien.hits.map { nsText.substring(with: $0.documentRange) }
        XCTAssertEqual(matchedSpellings, ["đi\u{0065}\u{0323}\u{0302}n", "đi\u{0065}\u{0302}\u{0323}n", "điện"])

        // NFD query matches NFC text too.
        let nfcDoc = NoteSearchDocument(id: UUID(), title: "Hóa đơn", text: "tiền cà phê\nđiện nước", modified: .now)
        let nfdQuery = NoteSearchEngine.search(query: "tie\u{0302}\u{0300}n", in: [nfcDoc])
        XCTAssertEqual(nfdQuery.hits.count, 1)
        let nfdHit = try XCTUnwrap(nfdQuery.hits.first)
        XCTAssertEqual(nfdHit.documentRange, NSRange(location: 0, length: "tiền".utf16.count))

        // Base character and partial-diacritic queries MUST NOT falsely match inside an NFD accented letter!
        XCTAssertTrue(NoteSearchEngine.search(query: "e", in: [NoteSearchDocument(id: UUID(), title: "NFD", text: "e\u{0302}\u{0301}", modified: .now)]).hits.isEmpty)
        XCTAssertTrue(NoteSearchEngine.search(query: "ê", in: [NoteSearchDocument(id: UUID(), title: "NFD", text: "e\u{0302}\u{0301}", modified: .now)]).hits.isEmpty)
        let afterAccented = NoteSearchEngine.search(query: "e", in: [NoteSearchDocument(id: UUID(), title: "NFD", text: "e\u{0302}\u{0301} e", modified: .now)])
        XCTAssertEqual(afterAccented.hits.map(\.documentRange), [NSRange(location: 4, length: 1)])
        XCTAssertTrue(NoteSearchEngine.search(query: "an", in: [doc]).hits.isEmpty, "plain 'an' must not match NFD 'a\\u{0306}n'")

        // Title-only canonical match (NFC query against NFD title).
        let titleHit = NoteSearchEngine.search(query: "hòa", in: [doc])
        XCTAssertEqual(titleHit.hits.count, 1)
        let firstTitleHit = try XCTUnwrap(titleHit.hits.first)
        XCTAssertTrue(firstTitleHit.isTitleOnly)
        XCTAssertEqual(firstTitleHit.documentRange, NSRange(location: 0, length: 0))
    }

    // MARK: - UTF-16 / Emoji / Repeated Hits / Alternate Separators

    func testEmojiAndSurrogatePairsPreserveExactUTF16Ranges() throws {
        let text = "👩‍👩‍👧 family 100\n👍🏽 coffee ☕️ 50K\n🇻🇳 trip 👩‍👩‍👧 200"
        let doc = NoteSearchDocument(id: UUID(), title: "✈️ Travel", text: text, modified: .now)
        let nsText = text as NSString

        let family = NoteSearchEngine.search(query: "👩‍👩‍👧", in: [doc])
        XCTAssertEqual(family.hits.count, 2)
        XCTAssertEqual(family.hits.map(\.lineNumber), [1, 3])
        for hit in family.hits {
            XCTAssertEqual(nsText.substring(with: hit.documentRange), "👩‍👩‍👧")
        }

        // Searching for a component emoji must not split a ZWJ grapheme cluster.
        let singleWoman = NoteSearchEngine.search(query: "👩", in: [doc])
        XCTAssertTrue(singleWoman.hits.isEmpty)

        // Searching after emoji yields accurate UTF-16 offset.
        let coffee = NoteSearchEngine.search(query: "coffee", in: [doc])
        XCTAssertEqual(coffee.hits.count, 1)
        let coffeeHit = try XCTUnwrap(coffee.hits.first)
        XCTAssertEqual(coffeeHit.lineNumber, 2)
        XCTAssertEqual(nsText.substring(with: coffeeHit.documentRange), "coffee")
    }

    func testRepeatedHitsBlankLinesAndAlternateLineSeparatorsMatchSourceLineRules() throws {
        let text = "alpha + ALPHA\r\n\r\n\u{2028}alpha\u{2029}\n\r\u{0B}\u{0C}\u{85}end alpha alpha\n"
        let doc = NoteSearchDocument(id: UUID(), title: "Separators", text: text, modified: .now)
        let nsText = text as NSString
        let sourceLines = SourceLine.split(text)

        let results = NoteSearchEngine.search(query: "alpha", in: [doc])
        XCTAssertEqual(results.hits.count, 5)
        XCTAssertEqual(results.hits.map(\.documentRange).map { nsText.substring(with: $0).lowercased() }, Array(repeating: "alpha", count: 5))

        // Every hit's 1-based line number and UTF-16 range must match SourceLine.split exactly.
        for hit in results.hits {
            let lineNum = try XCTUnwrap(hit.lineNumber)
            let sourceLine = sourceLines[lineNum - 1]
            XCTAssertEqual(sourceLine.number + 1, lineNum)
            XCTAssertGreaterThanOrEqual(hit.documentRange.location, sourceLine.utf16Offset)
            XCTAssertLessThanOrEqual(NSMaxRange(hit.documentRange), sourceLine.utf16Offset + sourceLine.text.utf16.count)
        }

        // Overlapping pattern "aa" in "aaaa" yields two non-overlapping hits.
        let overlapDoc = NoteSearchDocument(id: UUID(), title: "Overlap", text: "aaaa", modified: .now)
        let overlap = NoteSearchEngine.search(query: "aa", in: [overlapDoc])
        XCTAssertEqual(overlap.hits.map(\.documentRange), [NSRange(location: 0, length: 2), NSRange(location: 2, length: 2)])
    }

    func testFuzzedLineNumbersAgreeWithSourceLineSplit() throws {
        let pieces = ["", "hit", "hit hit", "\n", "\r\n", "\r", "\n\r", "\u{0B}", "\u{0C}", "\u{85}", "\u{2028}", "\u{2029}", "👩‍👩‍👧", "e\u{0301}"]
        var seed: UInt64 = 42
        var totalChecked = 0
        for _ in 0..<250 {
            var text = ""
            for _ in 0..<10 {
                seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
                text += pieces[Int(seed >> 33) % pieces.count]
            }
            let doc = NoteSearchDocument(id: UUID(), title: "Fuzz", text: text, modified: .now)
            let sourceLines = SourceLine.split(text)
            let results = NoteSearchEngine.search(query: "hit", in: [doc])
            for hit in results.hits {
                totalChecked += 1
                let lineNum = try XCTUnwrap(hit.lineNumber)
                let sourceLine = sourceLines[lineNum - 1]
                XCTAssertEqual((text as NSString).substring(with: hit.documentRange), "hit")
                XCTAssertGreaterThanOrEqual(hit.documentRange.location, sourceLine.utf16Offset)
                XCTAssertLessThanOrEqual(NSMaxRange(hit.documentRange), sourceLine.utf16Offset + sourceLine.text.utf16.count)
            }
        }
        XCTAssertGreaterThan(totalChecked, 100)
    }

    // MARK: - Title vs Body Hits, Ordering, Previews & Empty States

    func testTitleOnlyAndBodyHitsAndOrdering() throws {
        let now = Date.now
        let titleOnly = NoteSearchDocument(id: UUID(), title: "Budget 2026", text: "rent = 1200\nfood = 300", modified: now.addingTimeInterval(-600))
        let both = NoteSearchDocument(id: UUID(), title: "Trip Budget", text: "hotel = 500\nbudget limit = 900", modified: now.addingTimeInterval(-300))
        let bodyOnly = NoteSearchDocument(id: UUID(), title: "Weekly", text: "weekly budget = 400", modified: now)

        let results = NoteSearchEngine.search(query: "  budget  ", in: [titleOnly, both, bodyOnly])
        XCTAssertEqual(results.query, "budget")
        XCTAssertEqual(results.matchingNoteCount, 3)
        XCTAssertEqual(results.hits.count, 3)
        guard results.hits.count == 3 else { return }

        // Title-matching notes appear first (in recent order), then body-only notes (in recent order).
        XCTAssertEqual(results.hits.map(\.noteID), [both.id, titleOnly.id, bodyOnly.id])
        XCTAssertFalse(results.hits[0].isTitleOnly)
        XCTAssertEqual(results.hits[0].lineNumber, 2)
        XCTAssertNotNil(results.hits[0].titleMatchRange)

        XCTAssertTrue(results.hits[1].isTitleOnly)
        XCTAssertNil(results.hits[1].lineNumber)
        XCTAssertEqual(results.hits[1].documentRange, NSRange(location: 0, length: 0))

        XCTAssertFalse(results.hits[2].isTitleOnly)
        XCTAssertEqual(results.hits[2].lineNumber, 1)
    }

    func testEmptyAndWhitespaceQueriesReturnEmptyResults() {
        let doc = NoteSearchDocument(id: UUID(), title: "Note", text: "hello world", modified: .now)
        for query in ["", "   ", "\n\t  "] {
            let results = NoteSearchEngine.search(query: query, in: [doc])
            XCTAssertTrue(results.hits.isEmpty)
            XCTAssertEqual(results.matchingNoteCount, 0)
            XCTAssertEqual(results.query, "")
        }
    }

    func testPreviewCentersLongLineAndPreservesUTF16MatchRange() {
        let prefix = String(repeating: "long wrapped context ", count: 6) + "👩‍👩‍👧 "
        let target = "Tiền cà phê"
        let suffix = " " + String(repeating: "trailing details here ", count: 6)
        let line = (prefix + target + suffix) as NSString
        let localRange = line.range(of: target)

        let (preview, previewRange) = NoteSearchEngine.makePreview(line: line, matchRange: localRange, maxLength: 60)
        XCTAssertTrue(preview.hasPrefix("…"))
        XCTAssertTrue(preview.hasSuffix("…"))
        XCTAssertLessThanOrEqual(preview.utf16.count, 72)
        XCTAssertEqual((preview as NSString).substring(with: previewRange), target)
    }

    // MARK: - Revalidation

    func testRevalidateCatchesEditsShiftsRenamesAndDeletions() throws {
        let library = NoteLibrary(root: root, defaults: defaults) { url in
            try FileManager.default.removeItem(at: url)
        }
        let first = try XCTUnwrap(library.selected)
        library.rename(first, to: "Expenses")
        library.edit(first, text: "line one\ncoffee = 50K\ntea = 20K")

        let second = library.create()
        library.rename(second, to: "Vacation Plan")
        library.edit(second, text: "flight = 300 USD")

        let coffeeHit = try XCTUnwrap(NoteSearchEngine.search(query: "coffee", in: library).hits.first)
        let vacationHit = try XCTUnwrap(NoteSearchEngine.search(query: "vacation", in: library).hits.first)

        // Initially valid.
        XCTAssertEqual(
            NoteSearchEngine.revalidate(coffeeHit, in: library),
            .valid(noteID: first.id, range: coffeeHit.documentRange, highlight: true)
        )
        XCTAssertEqual(
            NoteSearchEngine.revalidate(vacationHit, in: library),
            .valid(noteID: second.id, range: NSRange(location: 0, length: 0), highlight: false)
        )

        // Inserting a line above shifts coffee to line 3 -> stale!
        library.edit(first, text: "header\nline one\ncoffee = 50K\ntea = 20K")
        XCTAssertEqual(NoteSearchEngine.revalidate(coffeeHit, in: library), .modified)

        // Replacing matched word at same offset -> stale!
        library.edit(first, text: "line one\ncocoa! = 50K\ntea = 20K")
        XCTAssertEqual(NoteSearchEngine.revalidate(coffeeHit, in: library), .modified)

        // Renaming title-only note so title no longer matches -> stale!
        library.rename(second, to: "Work Plan")
        XCTAssertEqual(NoteSearchEngine.revalidate(vacationHit, in: library), .modified)

        // Deleting note -> deleted!
        XCTAssertTrue(library.delete(first.id))
        XCTAssertEqual(NoteSearchEngine.revalidate(coffeeHit, in: library), .deleted)
    }

    // MARK: - Representative Many-Note Performance

    func testManyNoteSearchPerformanceIsResponsive() throws {
        let now = Date.now
        let wrapped = String(repeating: "Chi tiết hóa đơn tổng hợp tháng này ", count: 4)
        var documents: [NoteSearchDocument] = []
        documents.reserveCapacity(150)

        for noteIndex in 0..<150 {
            var lines: [String] = []
            lines.reserveCapacity(80)
            for lineIndex in 1...80 {
                if noteIndex % 5 == 0, lineIndex == 42 {
                    lines.append("👩‍👩‍👧 Khách sạn Đà Lạt = \(1_200 + noteIndex)K #an")
                } else if noteIndex % 4 == 0, lineIndex == 60 {
                    lines.append("tie\u{0302}\u{0300}n đi\u{0065}\u{0323}\u{0302}n tháng \(noteIndex % 12 + 1) = 450K")
                } else if lineIndex % 10 == 0 {
                    lines.append(wrapped + "100 USD")
                } else if lineIndex % 7 == 0 {
                    lines.append("")
                } else {
                    lines.append("item_\(lineIndex) = \(lineIndex * 100) + \(noteIndex)")
                }
            }
            let title = noteIndex % 15 == 0 ? "Chuyến đi Đà Lạt \(noteIndex)" : "Notepad \(noteIndex)"
            documents.append(NoteSearchDocument(
                id: UUID(),
                title: title,
                text: lines.joined(separator: "\n"),
                modified: now.addingTimeInterval(TimeInterval(-noteIndex * 60))
            ))
        }

        func measureMs(_ block: () -> NoteSearchResults) -> (ms: Double, results: NoteSearchResults) {
            let start = CFAbsoluteTimeGetCurrent()
            let results = block()
            let elapsedMs = (CFAbsoluteTimeGetCurrent() - start) * 1000
            return (elapsedMs, results)
        }

        let specific = measureMs {
            NoteSearchEngine.search(query: "khách sạn", in: documents, maxResults: NoteSearchEngine.defaultMaxResults)
        }
        let vietnameseCanonical = measureMs {
            NoteSearchEngine.search(query: "TIỀN ĐIỆN", in: documents, maxResults: NoteSearchEngine.defaultMaxResults)
        }
        let broad = measureMs {
            NoteSearchEngine.search(query: "100", in: documents, maxResults: NoteSearchEngine.defaultMaxResults)
        }
        let miss = measureMs {
            NoteSearchEngine.search(query: "zz_no_match_here_999", in: documents, maxResults: NoteSearchEngine.defaultMaxResults)
        }

        XCTAssertEqual(specific.results.hits.count, 30)
        XCTAssertEqual(vietnameseCanonical.results.hits.count, 38)
        XCTAssertEqual(broad.results.hits.count, NoteSearchEngine.defaultMaxResults)
        XCTAssertTrue(broad.results.isTruncated)
        XCTAssertTrue(miss.results.hits.isEmpty)

        print(String(
            format: "[NoteSearchPerf] 150 notes / 12,000 lines: specific=%.2fms (%d hits), vi-canonical=%.2fms (%d hits), broad-capped=%.2fms (%d/%d hits), miss=%.2fms",
            specific.ms, specific.results.hits.count,
            vietnameseCanonical.ms, vietnameseCanonical.results.hits.count,
            broad.ms, broad.results.hits.count, broad.results.totalMatchCount,
            miss.ms
        ))

        XCTAssertLessThan(specific.ms, 500)
        XCTAssertLessThan(vietnameseCanonical.ms, 500)
        XCTAssertLessThan(broad.ms, 500)
        XCTAssertLessThan(miss.ms, 500)
    }
}

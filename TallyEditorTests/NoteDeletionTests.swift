import XCTest

/// Deleting notes from the dropdown and ⌘1–⌘9. Every library lives in a temporary folder
/// with its own defaults suite, and "Trash" is a temporary folder, so the real Trash is untouched.
@MainActor
final class NoteDeletionTests: XCTestCase {
    private var root: URL!
    private var trash: URL!
    private var suite: String!
    private var defaults: UserDefaults!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appending(path: "NoteDeletionTests-\(UUID().uuidString)")
        trash = root.appending(path: "Trash")
        try FileManager.default.createDirectory(at: trash, withIntermediateDirectories: true)
        suite = "NoteDeletionTests-\(UUID().uuidString)"
        defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: root)
        defaults.removePersistentDomain(forName: suite)
    }

    private func makeLibrary() -> NoteLibrary {
        let trash = trash!
        return NoteLibrary(root: root, defaults: defaults) { url in
            try FileManager.default.moveItem(at: url, to: trash.appending(path: url.lastPathComponent))
        }
    }

    private func file(_ id: UUID) -> URL { root.appending(path: "Notes/\(id.uuidString).json") }

    /// Gives notes distinct save times so the most-recent order is deterministic.
    private func age(_ note: TallyNote, by seconds: TimeInterval, in library: NoteLibrary) throws {
        try FileManager.default.setAttributes(
            [.modificationDate: Date.now.addingTimeInterval(-seconds)], ofItemAtPath: file(note.id).path
        )
    }

    func testDeletingANoteMovesItsFileToTheTrashAndSurvivesRelaunch() throws {
        let library = makeLibrary()
        let keep = try XCTUnwrap(library.selected)
        let doomed = library.create()
        library.edit(doomed, text: "1 + 1")
        library.select(keep.id)

        XCTAssertTrue(library.delete(doomed.id))
        XCTAssertFalse(FileManager.default.fileExists(atPath: file(doomed.id).path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: trash.appending(path: "\(doomed.id.uuidString).json").path),
                      "The file is recoverable from the Trash")
        XCTAssertEqual(library.notes.map(\.id), [keep.id])
        XCTAssertEqual(library.selectedID, keep.id, "Deleting another note keeps the current one")
        XCTAssertFalse(NotesMenuModel(library: library).entries.contains { $0.id == doomed.id })

        let relaunched = makeLibrary()
        XCTAssertEqual(relaunched.notes.map(\.id), [keep.id])
        XCTAssertEqual(relaunched.selectedID, keep.id)
        XCTAssertEqual(relaunched.unreadableCount, 0)
    }

    func testDeletingTheCurrentNoteSelectsTheNextMostRecent() throws {
        let library = makeLibrary()
        let oldest = try XCTUnwrap(library.selected)
        let middle = library.create()
        let newest = library.create()
        try age(oldest, by: 300, in: library)
        try age(middle, by: 60, in: library)
        try age(newest, by: 10, in: library)
        let restored = makeLibrary()
        XCTAssertEqual(restored.recentNotes.map(\.id), [newest.id, middle.id, oldest.id])
        restored.select(newest.id)

        XCTAssertTrue(restored.delete(newest.id))
        XCTAssertEqual(restored.selectedID, middle.id)
        XCTAssertEqual(makeLibrary().selectedID, middle.id, "The new selection is remembered across launches")
    }

    func testDeletingTheLastNoteLeavesAFreshEmptyNote() throws {
        let library = makeLibrary()
        let only = try XCTUnwrap(library.selected)
        library.edit(only, text: "total")

        XCTAssertTrue(library.delete(only.id))
        let fresh = try XCTUnwrap(library.selected)
        XCTAssertNotEqual(fresh.id, only.id)
        XCTAssertEqual(library.notes.map(\.id), [fresh.id])
        XCTAssertEqual(fresh.text, "")
        XCTAssertEqual(fresh.title, "Untitled")

        let relaunched = makeLibrary()
        XCTAssertEqual(relaunched.notes.map(\.id), [fresh.id])
    }

    func testAFailedDeleteKeepsTheNote() throws {
        struct Refused: Error {}
        let library = NoteLibrary(root: root, defaults: defaults) { _ in throw Refused() }
        let note = try XCTUnwrap(library.selected)

        XCTAssertFalse(library.delete(note.id))
        XCTAssertEqual(library.notes.map(\.id), [note.id])
        XCTAssertEqual(library.selectedID, note.id)
        XCTAssertNotNil(library.deleteError)
        XCTAssertTrue(FileManager.default.fileExists(atPath: file(note.id).path))
        XCTAssertFalse(library.delete(UUID()), "Unknown IDs are ignored")
    }

    func testConfirmationNamesTheNoteAndDeletesOnlyWhenConfirmed() throws {
        let library = makeLibrary()
        let first = try XCTUnwrap(library.selected)
        library.rename(first, to: "Chi tiêu")
        let second = library.create()
        let flow = NoteDeletionFlow(library: library)

        XCTAssertNil(flow.prompt)
        flow.request(first.id)
        let prompt = try XCTUnwrap(flow.prompt)
        XCTAssertEqual(prompt.title, "Delete “Chi tiêu”?")
        XCTAssertTrue(prompt.message.contains("Trash"))
        XCTAssertTrue(flow.isPresented)

        flow.cancel()
        XCTAssertNil(flow.prompt)
        XCTAssertEqual(library.notes.count, 2, "Cancelling deletes nothing")

        flow.request(first.id)
        let again = try XCTUnwrap(flow.prompt)
        flow.isPresented = false  // The alert clears its binding while dismissing.
        XCTAssertTrue(flow.confirm(again))
        XCTAssertEqual(library.notes.map(\.id), [second.id])
        XCTAssertNil(flow.prompt)

        flow.request(UUID())
        XCTAssertNil(flow.prompt, "A note that no longer exists is never offered")
    }

    func testCommandDigitsFollowTheDropdownOrder() throws {
        let library = makeLibrary()
        var notes = [try XCTUnwrap(library.selected)]
        for _ in 1..<11 { notes.append(library.create()) }
        for (offset, note) in notes.enumerated() {
            try age(note, by: TimeInterval(offset * 10 + 5), in: library)
        }
        let restored = makeLibrary()
        let order = NotesMenuModel(library: restored).entries.map(\.id)
        XCTAssertEqual(order, notes.map(\.id))

        for digit in 1...9 {
            XCTAssertEqual(NoteShortcuts.target(digit: digit, in: restored), order[digit - 1], "⌘\(digit)")
        }
        XCTAssertNil(NoteShortcuts.target(digit: 0, in: restored))
        XCTAssertNil(NoteShortcuts.target(digit: 10, in: restored))
        XCTAssertNil(NoteShortcuts.target(digit: 1, in: restored, isRecordingShortcut: true),
                     "Shortcuts don't switch notes while Settings records a shortcut")

        XCTAssertTrue(restored.delete(order[0]))
        XCTAssertEqual(NoteShortcuts.target(digit: 1, in: restored), order[1], "⌘1 moves to the next note after a delete")
        XCTAssertEqual(NoteShortcuts.keyEquivalent(for: 3).character, "3")
    }

    func testFewerNotesThanDigitsLeavesLaterShortcutsUnused() throws {
        let library = makeLibrary()
        let only = try XCTUnwrap(library.selected)
        XCTAssertEqual(NoteShortcuts.target(digit: 1, in: library), only.id)
        XCTAssertNil(NoteShortcuts.target(digit: 2, in: library))
    }
}

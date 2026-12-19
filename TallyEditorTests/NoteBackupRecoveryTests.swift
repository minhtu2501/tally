import Foundation
import XCTest

/// Verifies safe copy-restore into `NoteLibrary`: fresh IDs, non-colliding titles,
/// untouched existing notes, legacy note format recovery, and rollback on write failure.
@MainActor
final class NoteBackupRecoveryTests: XCTestCase {
    private var root: URL!
    private var backupFolder: URL!
    private var suite: String!
    private var defaults: UserDefaults!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appending(path: "NoteBackupRecoveryTests-\(UUID().uuidString)")
        backupFolder = root.appending(path: "Backups", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: backupFolder, withIntermediateDirectories: true)
        suite = "NoteBackupRecoveryTests-\(UUID().uuidString)"
        defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    }

    override func tearDown() {
        // Restore permissions if a test made Notes read-only so cleanup succeeds.
        let notesFolder = root.appending(path: "Notes")
        try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: notesFolder.path)
        try? FileManager.default.removeItem(at: root)
        defaults.removePersistentDomain(forName: suite)
    }

    private func makeLibrary() -> NoteLibrary {
        NoteLibrary(root: root, defaults: defaults) { url in
            try FileManager.default.removeItem(at: url)
        }
    }

    func testBackupRecordsCaptureCurrentCommittedEditsAndRenames() throws {
        let library = makeLibrary()
        let first = try XCTUnwrap(library.selected)
        library.rename(first, to: "Monthly Budget")
        library.edit(first, text: "rent = 1200\nfood = 450\ntotal")

        let second = library.create()
        library.rename(second, to: "Trip")
        library.edit(second, text: "100 USD to VND")

        let records = library.backupRecords()
        XCTAssertEqual(records.count, 2)
        XCTAssertEqual(Set(records.map(\.id)), Set([first.id, second.id]))
        XCTAssertEqual(records.first { $0.id == first.id }?.title, "Monthly Budget")
        XCTAssertEqual(records.first { $0.id == first.id }?.text, "rent = 1200\nfood = 450\ntotal")
        XCTAssertEqual(records.first { $0.id == second.id }?.title, "Trip")
        XCTAssertEqual(records.first { $0.id == second.id }?.text, "100 USD to VND")
    }

    func testRestoreCreatesNewCopiesWithoutOverwritingCurrentNotesAndSurvivesRelaunch() throws {
        let library = makeLibrary()
        let current = try XCTUnwrap(library.selected)
        library.rename(current, to: "Dinner")
        library.edit(current, text: "meal = 80 USD")

        let store = NoteBackupStore()
        let snapshotEntry = try store.writeSnapshot(
            notes: library.backupRecords(),
            createdAt: Date(timeIntervalSince1970: 1_760_000_000),
            appVersion: "1.2.1",
            to: backupFolder
        )

        // Mutate the current note after the backup.
        library.edit(current, text: "meal = 150 USD\nchanged after backup")

        let loaded = try store.loadAndValidate(from: snapshotEntry.url)
        let firstRestore = try library.restoreCopies(from: loaded.notes)

        XCTAssertEqual(firstRestore.count, 1)
        let copy = try XCTUnwrap(firstRestore.first)
        XCTAssertNotEqual(copy.id, current.id, "Restored copy must use a fresh UUID")
        XCTAssertEqual(copy.title, "Dinner (Restored)")
        XCTAssertEqual(copy.text, "meal = 80 USD")
        XCTAssertEqual(current.text, "meal = 150 USD\nchanged after backup", "Current note must remain untouched")
        XCTAssertEqual(library.notes.count, 2)
        XCTAssertEqual(library.selectedID, copy.id)

        // Restoring the same snapshot a second time generates another non-colliding copy.
        let secondRestore = try library.restoreCopies(from: loaded.notes)
        XCTAssertEqual(secondRestore.first?.title, "Dinner (Restored 2)")
        XCTAssertEqual(library.notes.count, 3)

        // Relaunching loads all three cleanly with zero unreadable files.
        let relaunched = makeLibrary()
        XCTAssertEqual(relaunched.unreadableCount, 0)
        XCTAssertEqual(relaunched.notes.count, 3)
        XCTAssertEqual(relaunched.notes.first { $0.id == current.id }?.text, "meal = 150 USD\nchanged after backup")
        XCTAssertEqual(relaunched.notes.first { $0.id == copy.id }?.text, "meal = 80 USD")
    }

    func testRestoreFromLegacyNotesFolderPreservesCurrentNotes() throws {
        let library = makeLibrary()
        let current = try XCTUnwrap(library.selected)
        library.rename(current, to: "Current")
        library.edit(current, text: "1 + 1")

        // Write a legacy v1 Notes folder directly (no `modified` key, Apple reference-date timestamp).
        struct LegacyV1: Encodable {
            let version: Int
            let id: UUID
            let created: Date
            let title: String
            let text: String
        }
        let legacyDir = root.appending(path: "OldTallyNotes", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: legacyDir, withIntermediateDirectories: true)
        let legacyID = current.id // Even if the legacy note shares an existing UUID, recovery must never overwrite!
        let legacyData = try JSONEncoder().encode(
            LegacyV1(version: 1, id: legacyID, created: Date(timeIntervalSinceReferenceDate: 740_000_000), title: "Current", text: "old legacy calculation")
        )
        try legacyData.write(to: legacyDir.appending(path: "\(legacyID.uuidString).json"))

        let loaded = try NoteBackupStore().loadAndValidate(from: legacyDir)
        XCTAssertEqual(loaded.sourceKind, .legacyNotesFolder)

        let restored = try library.restoreCopies(from: loaded.notes)
        XCTAssertEqual(restored.count, 1)
        XCTAssertNotEqual(restored[0].id, current.id)
        XCTAssertEqual(restored[0].title, "Current (Restored)")
        XCTAssertEqual(restored[0].text, "old legacy calculation")
        XCTAssertEqual(current.text, "1 + 1")
    }

    func testRestoreFailureRollsBackAndLeavesStoreUnchanged() throws {
        let library = makeLibrary()
        let existing = try XCTUnwrap(library.selected)
        library.rename(existing, to: "Keep Me")
        library.edit(existing, text: "42")

        // Empty list must throw without changing anything.
        XCTAssertThrowsError(try library.restoreCopies(from: []))
        XCTAssertEqual(library.notes.map(\.id), [existing.id])

        // Simulate a failure while writing the second note by passing an invalid record version or read-only folder.
        let notesFolder = root.appending(path: "Notes")
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: notesFolder.path)
        let records = [
            NoteBackupRecord(version: 1, id: UUID(), created: .now, title: "A", text: "1"),
            NoteBackupRecord(version: 1, id: UUID(), created: .now, title: "B", text: "2"),
        ]

        XCTAssertThrowsError(try library.restoreCopies(from: records))
        XCTAssertEqual(library.notes.map(\.id), [existing.id], "In-memory library must stay unchanged on write failure")
        XCTAssertEqual(library.selectedID, existing.id)

        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: notesFolder.path)
        let filesOnDisk = try FileManager.default.contentsOfDirectory(atPath: notesFolder.path)
        XCTAssertEqual(filesOnDisk, ["\(existing.id.uuidString).json"], "No partial restored files may remain on disk")
    }
}

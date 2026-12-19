import Foundation
import XCTest

/// Tests snapshot encoding, atomic writes, retention, failure preservation, and validation
/// (including legacy Tally note files and Notes folders) using disposable directories only.
final class NoteBackupStoreTests: XCTestCase {
    private var root: URL!
    private var backupFolder: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appending(path: "NoteBackupStoreTests-\(UUID().uuidString)")
        backupFolder = root.appending(path: "Backups", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: backupFolder, withIntermediateDirectories: true)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: root)
    }

    private func sampleNotes() -> [NoteBackupRecord] {
        [
            NoteBackupRecord(
                version: 1,
                id: UUID(uuidString: "11111111-1111-4111-8111-111111111111")!,
                created: Date(timeIntervalSince1970: 1_700_000_000),
                modified: Date(timeIntervalSince1970: 1_700_003_600),
                title: "Dinner",
                text: "meal = 80 USD\n20% of meal\ntotal"
            ),
            NoteBackupRecord(
                version: 1,
                id: UUID(uuidString: "22222222-2222-4222-8222-222222222222")!,
                created: Date(timeIntervalSince1970: 1_700_010_000),
                modified: Date(timeIntervalSince1970: 1_700_020_000),
                title: "Chi tiêu",
                text: "Cafe 50K #an\n#an total"
            ),
        ]
    }

    func testWriteAndLoadRoundTripsSnapshotWithNoTempFilesLeftBehind() throws {
        let store = NoteBackupStore()
        let createdAt = Date(timeIntervalSince1970: 1_760_000_000.25)
        let notes = sampleNotes()

        let entry = try store.writeSnapshot(
            notes: notes, createdAt: createdAt, appVersion: "1.2.1", to: backupFolder, retentionLimit: 10
        )

        XCTAssertTrue(FileManager.default.fileExists(atPath: entry.url.path))
        XCTAssertTrue(entry.url.lastPathComponent.hasPrefix("tally-backup-"))
        XCTAssertEqual(entry.url.pathExtension, "json")
        XCTAssertEqual(entry.noteCount, 2)

        let dirContents = try FileManager.default.contentsOfDirectory(atPath: backupFolder.path)
        XCTAssertEqual(dirContents, [entry.url.lastPathComponent], "No stray temp or partial files remain")

        let loaded = try store.loadAndValidate(from: entry.url)
        XCTAssertEqual(loaded.sourceKind, .snapshot)
        XCTAssertEqual(loaded.notes, notes)
        XCTAssertEqual(loaded.createdAt.timeIntervalSince1970, createdAt.timeIntervalSince1970, accuracy: 0.01)
    }

    func testConsecutiveSameSecondSnapshotsUseUniqueFilenamesAndNeverOverwrite() throws {
        let store = NoteBackupStore()
        let timestamp = Date(timeIntervalSince1970: 1_760_000_000)

        let first = try store.writeSnapshot(
            notes: [sampleNotes()[0]], createdAt: timestamp, appVersion: "1.2.1", to: backupFolder, retentionLimit: 10
        )
        let second = try store.writeSnapshot(
            notes: sampleNotes(), createdAt: timestamp, appVersion: "1.2.1", to: backupFolder, retentionLimit: 10
        )

        XCTAssertNotEqual(first.url, second.url)
        XCTAssertTrue(FileManager.default.fileExists(atPath: first.url.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: second.url.path))
        XCTAssertEqual(try store.loadAndValidate(from: first.url).notes.count, 1)
        XCTAssertEqual(try store.loadAndValidate(from: second.url).notes.count, 2)
    }

    func testRetentionPrunesOnlyOldestTallyOwnedSnapshotsAndLeavesUnrelatedFilesUntouched() throws {
        let store = NoteBackupStore()
        let userFile = backupFolder.appending(path: "my-personal-notes.json")
        try Data(#"{"hello":"world"}"#.utf8).write(to: userFile)
        let misleadingName = backupFolder.appending(path: "tally-backup-not-from-tally.json")
        try Data(#"{"format":"other.app","version":1}"#.utf8).write(to: misleadingName)
        let subfolder = backupFolder.appending(path: "OtherFolder", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: subfolder, withIntermediateDirectories: true)

        var created: [BackupSnapshotEntry] = []
        for day in 0..<5 {
            let date = Date(timeIntervalSince1970: 1_760_000_000 + Double(day) * 86_400)
            let entry = try store.writeSnapshot(
                notes: sampleNotes(), createdAt: date, appVersion: "1.2.1", to: backupFolder, retentionLimit: 3
            )
            created.append(entry)
        }

        let listed = try store.listSnapshots(in: backupFolder)
        XCTAssertEqual(listed.map(\.url), [created[4].url, created[3].url, created[2].url])
        XCTAssertFalse(FileManager.default.fileExists(atPath: created[0].url.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: created[1].url.path))

        XCTAssertTrue(FileManager.default.fileExists(atPath: userFile.path), "Unrelated JSON must remain")
        XCTAssertTrue(FileManager.default.fileExists(atPath: misleadingName.path), "Non-Tally JSON with similar name must remain")
        XCTAssertTrue(FileManager.default.fileExists(atPath: subfolder.path), "User subdirectories must remain")
    }

    func testWriteFailureLeavesNoPartialFileAndDoesNotPruneKnownGoodBackups() throws {
        let goodStore = NoteBackupStore()
        var existing: [BackupSnapshotEntry] = []
        for day in 0..<3 {
            let date = Date(timeIntervalSince1970: 1_760_000_000 + Double(day) * 86_400)
            existing.append(try goodStore.writeSnapshot(
                notes: sampleNotes(), createdAt: date, appVersion: "1.2.1", to: backupFolder, retentionLimit: 3
            ))
        }

        struct DiskFull: LocalizedError {
            var errorDescription: String? { "Simulated disk full" }
        }
        var failingFS = NoteBackupFileSystem.live
        failingFS.moveItem = { _, _ in throw DiskFull() }
        let failingStore = NoteBackupStore(fileSystem: failingFS)

        XCTAssertThrowsError(
            try failingStore.writeSnapshot(
                notes: sampleNotes(),
                createdAt: Date(timeIntervalSince1970: 1_760_500_000),
                appVersion: "1.2.1",
                to: backupFolder,
                retentionLimit: 2
            )
        )

        let listed = try goodStore.listSnapshots(in: backupFolder)
        XCTAssertEqual(listed.count, 3, "Failed write must never prune existing known-good backups")
        XCTAssertEqual(Set(listed.map(\.url)), Set(existing.map(\.url)))

        let allEntries = try FileManager.default.contentsOfDirectory(atPath: backupFolder.path)
        XCTAssertEqual(allEntries.count, 3, "Temporary staging file must be cleaned up on failure")
    }

    func testUnavailableDestinationFailsCleanly() throws {
        let missing = root.appending(path: "UnmountedDrive/Backups", directoryHint: .isDirectory)
        let store = NoteBackupStore()
        XCTAssertThrowsError(
            try store.writeSnapshot(notes: sampleNotes(), createdAt: .now, appVersion: "1.2.1", to: missing, retentionLimit: 10)
        ) { error in
            guard case NoteBackupError.folderUnavailable = error else {
                return XCTFail("Expected folderUnavailable, got \(error)")
            }
        }
    }

    func testLoadsLegacySingleNoteFileAndLegacyNotesFolder() throws {
        struct LegacyRecord: Encodable {
            let version: Int
            let id: UUID
            let created: Date
            let title: String
            let text: String
        }

        let idA = UUID(uuidString: "AAAAAAAA-AAAA-4AAA-8AAA-AAAAAAAAAAAA")!
        let idB = UUID(uuidString: "BBBBBBBB-BBBB-4BBB-8BBB-BBBBBBBBBBBB")!
        let createdA = Date(timeIntervalSinceReferenceDate: 750_000_000)
        let createdB = Date(timeIntervalSinceReferenceDate: 750_010_000)

        let legacyFolder = root.appending(path: "LegacyNotes", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: legacyFolder, withIntermediateDirectories: true)

        let encoder = JSONEncoder()
        let fileA = legacyFolder.appending(path: "\(idA.uuidString).json")
        let fileB = legacyFolder.appending(path: "\(idB.uuidString).json")
        try encoder.encode(LegacyRecord(version: 1, id: idA, created: createdA, title: "Budget", text: "rent = 1200")).write(to: fileA)
        try encoder.encode(LegacyRecord(version: 1, id: idB, created: createdB, title: "Trip", text: "100 USD to VND")).write(to: fileB)
        // Finder metadata should be ignored in legacy folders.
        try Data("junk".utf8).write(to: legacyFolder.appending(path: ".DS_Store"))

        let store = NoteBackupStore()

        let single = try store.loadAndValidate(from: fileA)
        XCTAssertEqual(single.sourceKind, .legacyNoteFile)
        XCTAssertEqual(single.notes.count, 1)
        XCTAssertEqual(single.notes[0].id, idA)
        XCTAssertEqual(single.notes[0].title, "Budget")
        XCTAssertEqual(single.notes[0].text, "rent = 1200")
        XCTAssertNil(single.notes[0].modified)

        let folderLoaded = try store.loadAndValidate(from: legacyFolder)
        XCTAssertEqual(folderLoaded.sourceKind, .legacyNotesFolder)
        XCTAssertEqual(folderLoaded.notes.map(\.id), [idA, idB])
        XCTAssertEqual(folderLoaded.notes.map(\.title), ["Budget", "Trip"])
    }

    func testRejectsCorruptUnsupportedAndEmptySnapshotsBeforeRestore() throws {
        let store = NoteBackupStore()

        let truncated = root.appending(path: "truncated.json")
        try Data("{not valid json".utf8).write(to: truncated)
        XCTAssertThrowsError(try store.loadAndValidate(from: truncated))

        let futureVersion = root.appending(path: "future.json")
        try Data(#"{"format":"tally.note-backup","version":99,"createdAt":"2026-12-18T10:00:00Z","notes":[]}"#.utf8)
            .write(to: futureVersion)
        XCTAssertThrowsError(try store.loadAndValidate(from: futureVersion)) { error in
            guard case NoteBackupError.unsupportedVersion(99) = error else {
                return XCTFail("Expected unsupportedVersion(99), got \(error)")
            }
        }

        let emptyNotes = root.appending(path: "empty.json")
        try Data(#"{"format":"tally.note-backup","version":1,"createdAt":"2026-12-18T10:00:00Z","notes":[]}"#.utf8)
            .write(to: emptyNotes)
        XCTAssertThrowsError(try store.loadAndValidate(from: emptyNotes)) { error in
            guard case NoteBackupError.emptySnapshot = error else {
                return XCTFail("Expected emptySnapshot, got \(error)")
            }
        }

        let wrongFormat = root.appending(path: "other.json")
        try Data(#"{"format":"other.backup","version":1,"notes":[]}"#.utf8).write(to: wrongFormat)
        XCTAssertThrowsError(try store.loadAndValidate(from: wrongFormat))

        let corruptLegacyFolder = root.appending(path: "CorruptLegacy", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: corruptLegacyFolder, withIntermediateDirectories: true)
        try Data(#"{"not":"a tally note"}"#.utf8).write(to: corruptLegacyFolder.appending(path: "random.json"))
        XCTAssertThrowsError(try store.loadAndValidate(from: corruptLegacyFolder))
    }

    func testListingAndPruningIgnoreSymlinksAndAliasesAndNeverDeleteExternalSnapshots() throws {
        let store = NoteBackupStore()

        // Create a valid snapshot outside the selected backup folder.
        let externalFolder = root.appending(path: "External", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: externalFolder, withIntermediateDirectories: true)
        let externalSnapshot = try store.writeSnapshot(
            notes: sampleNotes(),
            createdAt: Date(timeIntervalSince1970: 1_750_000_000),
            appVersion: "1.2.1",
            to: externalFolder,
            retentionLimit: 10
        )

        // Create 2 real snapshots inside backupFolder.
        let real1 = try store.writeSnapshot(
            notes: sampleNotes(),
            createdAt: Date(timeIntervalSince1970: 1_760_000_000),
            appVersion: "1.2.1",
            to: backupFolder,
            retentionLimit: 10
        )
        let real2 = try store.writeSnapshot(
            notes: sampleNotes(),
            createdAt: Date(timeIntervalSince1970: 1_760_086_400),
            appVersion: "1.2.1",
            to: backupFolder,
            retentionLimit: 10
        )

        // Place symlinks and a Finder alias inside backupFolder with Tally snapshot names:
        // one pointing to the older external snapshot, two duplicate symlinks pointing to real1,
        // and a Finder alias pointing to the external snapshot.
        let externalSymlink = backupFolder.appending(path: "tally-backup-2025-06-15T00-00-00Z.json")
        try FileManager.default.createSymbolicLink(at: externalSymlink, withDestinationURL: externalSnapshot.url)

        let dupLinkA = backupFolder.appending(path: "tally-backup-2025-10-09T08-53-20Z-dupA.json")
        let dupLinkB = backupFolder.appending(path: "tally-backup-2025-10-09T08-53-20Z-dupB.json")
        try FileManager.default.createSymbolicLink(at: dupLinkA, withDestinationURL: real1.url)
        try FileManager.default.createSymbolicLink(at: dupLinkB, withDestinationURL: real1.url)

        let finderAlias = backupFolder.appending(path: "tally-backup-2025-06-16T00-00-00Z.json")
        let aliasData = try externalSnapshot.url.bookmarkData(
            options: .suitableForBookmarkFile,
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        )
        try URL.writeBookmarkData(aliasData, to: finderAlias)

        // Listing must include only the 2 real owned files inside backupFolder.
        let listedBefore = try store.listSnapshots(in: backupFolder)
        XCTAssertEqual(listedBefore.map(\.url), [real2.url, real1.url])

        // Writing a 3rd real snapshot with retentionLimit = 3 must keep all 3 real snapshots,
        // must not count the symlinks/alias toward retention, and must never delete the external file.
        let real3 = try store.writeSnapshot(
            notes: sampleNotes(),
            createdAt: Date(timeIntervalSince1970: 1_760_172_800),
            appVersion: "1.2.1",
            to: backupFolder,
            retentionLimit: 3
        )

        let listedAfter = try store.listSnapshots(in: backupFolder)
        XCTAssertEqual(listedAfter.map(\.url), [real3.url, real2.url, real1.url])
        XCTAssertTrue(FileManager.default.fileExists(atPath: externalSnapshot.url.path), "External snapshot must never be deleted")
        XCTAssertTrue(FileManager.default.fileExists(atPath: real1.url.path), "Duplicate symlinks must not cause real snapshots to be pruned")
    }

    func testPruneEnforcesRetentionWhenClockRollsBackBehindNewerSnapshots() throws {
        let store = NoteBackupStore()

        // Existing 3 newer snapshots: days 10, 9, 8.
        let day8 = try store.writeSnapshot(
            notes: sampleNotes(),
            createdAt: Date(timeIntervalSince1970: 1_760_800_000),
            appVersion: "1.2.1",
            to: backupFolder,
            retentionLimit: 3
        )
        let day9 = try store.writeSnapshot(
            notes: sampleNotes(),
            createdAt: Date(timeIntervalSince1970: 1_760_900_000),
            appVersion: "1.2.1",
            to: backupFolder,
            retentionLimit: 3
        )
        let day10 = try store.writeSnapshot(
            notes: sampleNotes(),
            createdAt: Date(timeIntervalSince1970: 1_761_000_000),
            appVersion: "1.2.1",
            to: backupFolder,
            retentionLimit: 3
        )

        // Clock rolls back to day 5; write must still enforce retentionLimit = 3
        // by preserving day 5 and keeping only the 2 newest prior snapshots (days 10 and 9).
        let rolledBack = try store.writeSnapshot(
            notes: sampleNotes(),
            createdAt: Date(timeIntervalSince1970: 1_760_500_000),
            appVersion: "1.2.1",
            to: backupFolder,
            retentionLimit: 3
        )

        let listed = try store.listSnapshots(in: backupFolder)
        XCTAssertEqual(listed.count, 3, "Retention limit must still be enforced after a clock rollback")
        XCTAssertEqual(Set(listed.map(\.url)), Set([day10.url, day9.url, rolledBack.url]))
        XCTAssertFalse(FileManager.default.fileExists(atPath: day8.url.path), "Oldest non-protected snapshot must be pruned")
        XCTAssertTrue(FileManager.default.fileExists(atPath: rolledBack.url.path), "Just-written snapshot must be preserved")
    }

    func testPruneRechecksLinkStatusBeforeRemoval() throws {
        let liveStore = NoteBackupStore()
        let externalFolder = root.appending(path: "ExternalTarget", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: externalFolder, withIntermediateDirectories: true)
        let externalFile = try liveStore.writeSnapshot(
            notes: sampleNotes(),
            createdAt: Date(timeIntervalSince1970: 1_750_000_000),
            appVersion: "1.2.1",
            to: externalFolder,
            retentionLimit: 10
        ).url

        let oldest = try liveStore.writeSnapshot(
            notes: sampleNotes(),
            createdAt: Date(timeIntervalSince1970: 1_760_000_000),
            appVersion: "1.2.1",
            to: backupFolder,
            retentionLimit: 10
        ).url
        _ = try liveStore.writeSnapshot(
            notes: sampleNotes(),
            createdAt: Date(timeIntervalSince1970: 1_760_100_000),
            appVersion: "1.2.1",
            to: backupFolder,
            retentionLimit: 10
        )

        // Simulate `oldest` being swapped to a symlink after `listSnapshots` reads it,
        // right before `pruneExcessSnapshots` removes it.
        var swappedFS = NoteBackupFileSystem.live
        let liveRead = NoteBackupFileSystem.live.readData
        let removeCalls = LockedURLList()
        swappedFS.readData = { url in
            let data = try liveRead(url)
            if url.resolvingSymlinksInPath().standardizedFileURL == oldest.resolvingSymlinksInPath().standardizedFileURL {
                try? FileManager.default.removeItem(at: oldest)
                try? FileManager.default.createSymbolicLink(at: oldest, withDestinationURL: externalFile)
            }
            return data
        }
        swappedFS.removeItem = { url in
            removeCalls.append(url)
            try NoteBackupFileSystem.live.removeItem(url)
        }

        let store = NoteBackupStore(fileSystem: swappedFS)
        _ = try store.writeSnapshot(
            notes: sampleNotes(),
            createdAt: Date(timeIntervalSince1970: 1_760_200_000),
            appVersion: "1.2.1",
            to: backupFolder,
            retentionLimit: 2
        )

        XCTAssertTrue(removeCalls.values.isEmpty, "Swapped symlink must be skipped by pre-removal recheck")
        XCTAssertTrue(FileManager.default.fileExists(atPath: externalFile.path), "External target must remain untouched")
    }
}

private final class LockedURLList: @unchecked Sendable {
    private let lock = NSLock()
    private var items: [URL] = []

    var values: [URL] { lock.withLock { items } }
    func append(_ url: URL) { lock.withLock { items.append(url) } }
}

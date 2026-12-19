import AppKit
import Foundation
import XCTest

/// Verifies opt-in backup preferences, bookmark persistence across relaunch/rename,
/// daily scheduling (including due-on-launch and wake), no parallel snapshots,
/// failure preservation, and validated restore via `NoteBackupController`.
@MainActor
final class NoteBackupControllerTests: XCTestCase {
    private var root: URL!
    private var backupFolder: URL!
    private var suite: String!
    private var defaults: UserDefaults!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appending(path: "NoteBackupControllerTests-\(UUID().uuidString)")
        backupFolder = root.appending(path: "UserBackups", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: backupFolder, withIntermediateDirectories: true)
        suite = "NoteBackupControllerTests-\(UUID().uuidString)"
        defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: root)
        defaults.removePersistentDomain(forName: suite)
    }

    private func makeLibrary() -> NoteLibrary {
        NoteLibrary(root: root, defaults: defaults) { url in
            try FileManager.default.removeItem(at: url)
        }
    }

    private func utcCalendar() -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }

    func testBackupsAreOptInByDefaultAndNeverRunWithoutUserSelectedFolder() async throws {
        let library = makeLibrary()
        let preferences = TallyPreferences(defaults: defaults)
        let controller = NoteBackupController(library: library, preferences: preferences)

        XCTAssertFalse(controller.isEnabled)
        XCTAssertNil(controller.folderPath)

        let ran = await controller.runAutomaticBackupIfDue()
        XCTAssertFalse(ran)
        XCTAssertNil(preferences.backupLastSuccessDate)

        let manual = await controller.backupNow()
        XCTAssertFalse(manual)
        XCTAssertNotNil(preferences.backupLastFailureMessage)
    }

    func testRejectsSelectingTallyNotesFolderAsBackupDestination() throws {
        let library = makeLibrary()
        let preferences = TallyPreferences(defaults: defaults)
        let controller = NoteBackupController(library: library, preferences: preferences)

        XCTAssertThrowsError(try controller.chooseFolder(library.folder)) { error in
            XCTAssertEqual(error as? NoteBackupError, .folderInsideNotesDirectory)
        }
        let nested = library.folder.appending(path: "Subfolder", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: true)
        XCTAssertThrowsError(try controller.chooseFolder(nested)) { error in
            XCTAssertEqual(error as? NoteBackupError, .folderInsideNotesDirectory)
        }
        XCTAssertNil(controller.folderPath)
    }

    func testFolderChoiceAndStatusSurviveRelaunchAndFolderRename() async throws {
        let clock = TestClock("2026-12-18T10:00:00Z")
        let library = makeLibrary()
        let note = try XCTUnwrap(library.selected)
        library.rename(note, to: "Expenses")
        library.edit(note, text: "100 + 250")

        let preferences = TallyPreferences(defaults: defaults)
        let controller = NoteBackupController(
            library: library, preferences: preferences, now: { clock.now }, calendar: utcCalendar()
        )
        try controller.chooseFolder(backupFolder)
        controller.setEnabled(true)
        let ok = await controller.backupNow()
        XCTAssertTrue(ok)
        XCTAssertEqual(preferences.backupLastSuccessCount, 1)
        XCTAssertNil(preferences.backupLastFailureMessage)

        // Rename the folder on disk before "relaunching" to verify macOS bookmark resolution.
        let renamedFolder = root.appending(path: "RenamedBackups", directoryHint: .isDirectory)
        try FileManager.default.moveItem(at: backupFolder, to: renamedFolder)

        let relaunchedPreferences = TallyPreferences(defaults: defaults)
        let relaunchedLibrary = makeLibrary()
        let relaunched = NoteBackupController(
            library: relaunchedLibrary, preferences: relaunchedPreferences, now: { clock.now }, calendar: utcCalendar()
        )
        XCTAssertTrue(relaunched.isEnabled)
        XCTAssertEqual(relaunchedPreferences.backupLastSuccessCount, 1)

        let snapshots = try await relaunched.listSnapshots()
        XCTAssertEqual(snapshots.count, 1)
        XCTAssertEqual(
            URL(fileURLWithPath: try XCTUnwrap(relaunched.folderPath)).resolvingSymlinksInPath().standardizedFileURL,
            renamedFolder.resolvingSymlinksInPath().standardizedFileURL
        )
    }

    func testDueOnLaunchAfterMissedDayAndDailySchedulingOnTimerAndWake() async throws {
        let clock = TestClock("2026-12-16T09:00:00Z")
        let wakes = NotificationCenter()
        let library = makeLibrary()
        library.edit(try XCTUnwrap(library.selected), text: "10 + 20")

        let preferences = TallyPreferences(defaults: defaults)
        let firstLaunch = NoteBackupController(
            library: library, preferences: preferences, now: { clock.now }, calendar: utcCalendar()
        )
        try firstLaunch.chooseFolder(backupFolder)
        firstLaunch.setEnabled(true)
        let firstResult = await firstLaunch.backupNow()
        XCTAssertTrue(firstResult)
        XCTAssertEqual(try NoteBackupStore().listSnapshots(in: backupFolder).count, 1)

        // Skip a full day (Dec 17 missed) and relaunch on Dec 18.
        clock.set("2026-12-18T08:30:00Z")
        let relaunched = NoteBackupController(
            library: makeLibrary(),
            preferences: TallyPreferences(defaults: defaults),
            now: { clock.now },
            calendar: utcCalendar()
        )
        relaunched.keepBackupsCurrent(every: .milliseconds(10), afterWake: .zero, notifications: wakes)
        defer { relaunched.stopScheduling() }

        await waitAsync("due-on-launch snapshot") {
            (try? NoteBackupStore().listSnapshots(in: self.backupFolder).count) == 2
        }

        // Additional ticks on the same day must not create another automatic snapshot.
        let readsBefore = clock.reads
        await waitAsync("several timer checks") { clock.reads >= readsBefore + 5 }
        XCTAssertEqual(try NoteBackupStore().listSnapshots(in: backupFolder).count, 2)

        // Advance to Dec 19 -> periodic timer triggers the next daily snapshot.
        clock.set("2026-12-19T00:05:00Z")
        await waitAsync("next day timer snapshot") {
            (try? NoteBackupStore().listSnapshots(in: self.backupFolder).count) == 3
        }

        // Advance to Dec 20 and post a wake notification -> triggers daily snapshot after wake.
        relaunched.stopScheduling()
        relaunched.keepBackupsCurrent(every: .seconds(3600), afterWake: .zero, notifications: wakes)
        clock.set("2026-12-20T07:00:00Z")
        wakes.post(name: NSWorkspace.didWakeNotification, object: nil)
        await waitAsync("wake snapshot") {
            (try? NoteBackupStore().listSnapshots(in: self.backupFolder).count) == 4
        }
    }

    func testPreventsParallelSnapshotsWhenTriggeredConcurrently() async throws {
        let gate = AsyncGate()
        let writeCount = LockedCounter()
        var slowFS = NoteBackupFileSystem.live
        let liveWrite = NoteBackupFileSystem.live.writeData
        slowFS.writeData = { data, url in
            writeCount.increment()
            gate.wait()
            try liveWrite(data, url)
        }

        let library = makeLibrary()
        library.edit(try XCTUnwrap(library.selected), text: "50 * 2")
        let preferences = TallyPreferences(defaults: defaults)
        let controller = NoteBackupController(
            library: library,
            preferences: preferences,
            store: NoteBackupStore(fileSystem: slowFS),
            calendar: utcCalendar()
        )
        try controller.chooseFolder(backupFolder)
        controller.setEnabled(true)

        let first = Task { await controller.backupNow() }
        defer { gate.open() }
        await waitAsync("first backup started") { writeCount.value == 1 && controller.isBackingUp }

        // A second concurrent call must not start a parallel write.
        let second = await controller.runAutomaticBackupIfDue()
        XCTAssertFalse(second)
        XCTAssertEqual(writeCount.value, 1)

        gate.open()
        let firstSucceeded = await first.value
        XCTAssertTrue(firstSucceeded)
        XCTAssertFalse(controller.isBackingUp)
        XCTAssertEqual(writeCount.value, 1)
        XCTAssertEqual(try NoteBackupStore().listSnapshots(in: backupFolder).count, 1)
    }

    func testUnavailableDestinationPreservesLastSuccessAndRespectsRetryCooldown() async throws {
        let clock = TestClock("2026-12-18T09:00:00Z")
        let library = makeLibrary()
        library.edit(try XCTUnwrap(library.selected), text: "10 + 5")
        let preferences = TallyPreferences(defaults: defaults)
        let controller = NoteBackupController(
            library: library,
            preferences: preferences,
            now: { clock.now },
            calendar: utcCalendar(),
            retryCooldown: 3600
        )
        try controller.chooseFolder(backupFolder)
        controller.setEnabled(true)
        let initial = await controller.backupNow()
        XCTAssertTrue(initial)
        let goodDate = try XCTUnwrap(preferences.backupLastSuccessDate)

        // Move to the next day and remove the destination folder (simulating unmounted drive).
        clock.set("2026-12-19T09:00:00Z")
        try FileManager.default.removeItem(at: backupFolder)

        let failedAuto = await controller.runAutomaticBackupIfDue()
        XCTAssertFalse(failedAuto)
        XCTAssertEqual(preferences.backupLastSuccessDate, goodDate, "Last good backup timestamp stays visible")
        XCTAssertNotNil(preferences.backupLastFailureMessage)
        XCTAssertEqual(preferences.backupLastFailureDate, clock.now)

        // Within cooldown (5 minutes later), automatic check should not retry.
        clock.set("2026-12-19T09:05:00Z")
        XCTAssertFalse(controller.isAutomaticBackupDue())

        // Recreate destination; manual Backup Now always attempts immediately and clears failure.
        try FileManager.default.createDirectory(at: backupFolder, withIntermediateDirectories: true)
        let recovered = await controller.backupNow()
        XCTAssertTrue(recovered)
        XCTAssertNil(preferences.backupLastFailureMessage)
        XCTAssertEqual(preferences.backupLastSuccessDate, clock.now)
    }

    func testValidatedRecoveryThroughControllerRestoresCopiesWithoutOverwritingCurrentNotes() async throws {
        let library = makeLibrary()
        let note = try XCTUnwrap(library.selected)
        library.rename(note, to: "Savings")
        library.edit(note, text: "1000 USD")

        let preferences = TallyPreferences(defaults: defaults)
        let controller = NoteBackupController(library: library, preferences: preferences)
        try controller.chooseFolder(backupFolder)
        let backedUp = await controller.backupNow()
        XCTAssertTrue(backedUp)

        library.edit(note, text: "2500 USD")

        let snapshots = try await controller.listSnapshots()
        XCTAssertEqual(snapshots.count, 1)
        let loaded = try await controller.inspectSnapshot(at: snapshots[0].url)
        let restored = try controller.restoreSnapshot(loaded)

        XCTAssertEqual(restored.count, 1)
        XCTAssertEqual(restored[0].title, "Savings (Restored)")
        XCTAssertEqual(restored[0].text, "1000 USD")
        XCTAssertEqual(note.text, "2500 USD")
        XCTAssertNotNil(controller.lastRestoreSummary)
    }

    func testSwitchingOrClearingDestinationResetsStatusAndMakesReplacementFolderDueImmediately() async throws {
        let clock = TestClock("2026-12-18T10:00:00Z")
        let library = makeLibrary()
        library.edit(try XCTUnwrap(library.selected), text: "10 + 20")

        let preferences = TallyPreferences(defaults: defaults)
        let controller = NoteBackupController(
            library: library, preferences: preferences, now: { clock.now }, calendar: utcCalendar()
        )
        try controller.chooseFolder(backupFolder)
        controller.setEnabled(true)
        let firstOK = await controller.backupNow()
        XCTAssertTrue(firstOK)
        XCTAssertNotNil(preferences.backupLastSuccessDate)
        XCTAssertFalse(controller.isAutomaticBackupDue())

        // Re-picking the same folder preserves its status and does not make it due again.
        try controller.chooseFolder(backupFolder)
        XCTAssertNotNil(preferences.backupLastSuccessDate)
        XCTAssertEqual(preferences.backupLastSuccessCount, 1)
        XCTAssertFalse(controller.isAutomaticBackupDue())

        // Switching to a new empty folder on the same day clears prior destination status
        // and immediately triggers a backup when scheduling is active.
        let replacementFolder = root.appending(path: "ReplacementBackups", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: replacementFolder, withIntermediateDirectories: true)

        controller.keepBackupsCurrent(every: .seconds(3600), afterWake: .seconds(3600), notifications: NotificationCenter())
        defer { controller.stopScheduling() }

        try controller.chooseFolder(replacementFolder)
        await waitAsync("replacement folder receives immediate snapshot") {
            (try? NoteBackupStore().listSnapshots(in: replacementFolder).count) == 1
        }
        XCTAssertNotNil(preferences.backupLastSuccessDate)

        // Clearing the folder clears last success metadata as well.
        controller.clearFolder()
        XCTAssertNil(preferences.backupLastSuccessDate)
        XCTAssertNil(preferences.backupLastSuccessCount)
        XCTAssertNil(preferences.backupLastFailureMessage)
    }

    func testRePickingRenamedSameDestinationPreservesStatus() async throws {
        let clock = TestClock("2026-12-18T10:00:00Z")
        let library = makeLibrary()
        library.edit(try XCTUnwrap(library.selected), text: "42")

        let preferences = TallyPreferences(defaults: defaults)
        let controller = NoteBackupController(
            library: library, preferences: preferences, now: { clock.now }, calendar: utcCalendar()
        )
        try controller.chooseFolder(backupFolder)
        controller.setEnabled(true)
        let ok = await controller.backupNow()
        XCTAssertTrue(ok)
        let originalDate = try XCTUnwrap(preferences.backupLastSuccessDate)

        // Rename the folder on disk and manually re-pick the renamed URL.
        let renamed = root.appending(path: "RenamedSameFolder", directoryHint: .isDirectory)
        try FileManager.default.moveItem(at: backupFolder, to: renamed)
        try controller.chooseFolder(renamed)

        XCTAssertEqual(preferences.backupLastSuccessDate, originalDate, "Re-picking the renamed same folder preserves last success")
        XCTAssertEqual(preferences.backupLastSuccessCount, 1)
        XCTAssertFalse(controller.isAutomaticBackupDue())
    }

    func testChangingOrClearingDestinationDuringInFlightBackupDoesNotWriteStaleState() async throws {
        let gate = AsyncGate()
        let writeCount = LockedCounter()
        var slowFS = NoteBackupFileSystem.live
        let liveWrite = NoteBackupFileSystem.live.writeData
        slowFS.writeData = { data, url in
            let attempt = writeCount.incrementAndGet()
            if attempt == 1 {
                gate.wait()
            }
            try liveWrite(data, url)
        }

        let clock = TestClock("2026-12-18T10:00:00Z")
        let library = makeLibrary()
        library.edit(try XCTUnwrap(library.selected), text: "7 * 6")
        let preferences = TallyPreferences(defaults: defaults)
        let controller = NoteBackupController(
            library: library,
            preferences: preferences,
            store: NoteBackupStore(fileSystem: slowFS),
            now: { clock.now },
            calendar: utcCalendar()
        )
        try controller.chooseFolder(backupFolder)
        controller.setEnabled(true)

        // Start a slow backup to Folder A, then clear the folder while it is in flight.
        let inFlight = Task { await controller.backupNow() }
        defer { gate.open() }
        await waitAsync("first backup enters write") { writeCount.value == 1 && controller.isBackingUp }

        controller.clearFolder()
        gate.open()
        _ = await inFlight.value

        XCTAssertNil(preferences.backupLastSuccessDate, "Cleared destination must not receive stale success state")
        XCTAssertNil(preferences.backupLastSuccessCount)
        XCTAssertNil(preferences.backupLastFailureMessage)

        // Now test switching from Folder A to Folder B while Folder A is in flight with daily enabled.
        let gate2 = AsyncGate()
        let writeCount2 = LockedCounter()
        var slowFS2 = NoteBackupFileSystem.live
        slowFS2.writeData = { data, url in
            let attempt = writeCount2.incrementAndGet()
            if attempt == 1 {
                gate2.wait()
            }
            try liveWrite(data, url)
        }
        let controller2 = NoteBackupController(
            library: library,
            preferences: preferences,
            store: NoteBackupStore(fileSystem: slowFS2),
            now: { clock.now },
            calendar: utcCalendar()
        )
        let folderB = root.appending(path: "FolderB", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folderB, withIntermediateDirectories: true)

        try controller2.chooseFolder(backupFolder)
        controller2.setEnabled(true)
        let firstRun = Task { await controller2.backupNow() }
        defer { gate2.open() }
        await waitAsync("second scenario backup enters write") { writeCount2.value == 1 && controller2.isBackingUp }

        try controller2.chooseFolder(folderB)
        gate2.open()
        _ = await firstRun.value

        // Folder B must receive its own backup rather than inheriting Folder A's stale success.
        // The snapshot appears on disk before the main actor records success.
        await waitAsync("replacement folder B gets backed up after in-flight finishes") {
            !controller2.isBackingUp && (try? NoteBackupStore().listSnapshots(in: folderB).count) == 1
        }
        XCTAssertEqual(preferences.backupLastSuccessDate, clock.now)
        XCTAssertNil(preferences.backupLastFailureMessage)
    }

    func testPartialLibraryWithUnreadableNoteFilesRefusesToPruneAndSurfacesIncompleteCondition() async throws {
        // Seed a Notes directory with 1 valid note AND 1 corrupt unreadable JSON file.
        let initialLibrary = makeLibrary()
        let validNote = try XCTUnwrap(initialLibrary.selected)
        initialLibrary.rename(validNote, to: "Healthy Note")
        initialLibrary.edit(validNote, text: "100 + 200")

        let corruptFile = root.appending(path: "Notes/\(UUID().uuidString).json")
        try Data("{corrupt json".utf8).write(to: corruptFile)

        // Relaunch library so `unreadableCount == 1` while `notes.count == 1`.
        let partialLibrary = makeLibrary()
        XCTAssertEqual(partialLibrary.notes.count, 1)
        XCTAssertEqual(partialLibrary.unreadableCount, 1)
        XCTAssertNil(partialLibrary.folderError)

        // Seed 2 existing known-good snapshots with retentionLimit = 1.
        let store = NoteBackupStore()
        let good1 = try store.writeSnapshot(
            notes: [NoteBackupRecord(version: 1, id: UUID(), created: .now, title: "Old 1", text: "1")],
            createdAt: Date(timeIntervalSince1970: 1_760_000_000),
            appVersion: "1.2.1",
            to: backupFolder,
            retentionLimit: 10
        )
        let good2 = try store.writeSnapshot(
            notes: [NoteBackupRecord(version: 1, id: UUID(), created: .now, title: "Old 2", text: "2")],
            createdAt: Date(timeIntervalSince1970: 1_760_100_000),
            appVersion: "1.2.1",
            to: backupFolder,
            retentionLimit: 10
        )

        let preferences = TallyPreferences(defaults: defaults)
        preferences.backupLastSuccessDate = good2.createdAt
        preferences.backupLastSuccessCount = 1

        let controller = NoteBackupController(
            library: partialLibrary,
            preferences: preferences,
            retentionLimit: 1
        )
        try controller.chooseFolder(backupFolder)
        // Restore lastSuccessDate to simulate a prior good backup on this same destination.
        preferences.backupLastSuccessDate = good2.createdAt
        preferences.backupLastSuccessCount = 1

        let ok = await controller.backupNow()
        XCTAssertFalse(ok, "Backup must refuse to write/prune when unreadable note files would be omitted")
        XCTAssertNotNil(preferences.backupLastFailureMessage)
        XCTAssertEqual(preferences.backupLastSuccessDate, good2.createdAt, "Last good backup status stays preserved")

        let remaining = try store.listSnapshots(in: backupFolder)
        XCTAssertEqual(Set(remaining.map(\.url)), Set([good1.url, good2.url]), "Known-good backups must not be pruned")
    }
}

private final class TestClock: @unchecked Sendable {
    private let lock = NSLock()
    private var current: Date
    private var readCount = 0

    init(_ iso: String) {
        current = try! Date(iso, strategy: .iso8601)
    }

    var now: Date {
        lock.withLock {
            readCount += 1
            return current
        }
    }

    var reads: Int { lock.withLock { readCount } }

    func set(_ iso: String) {
        lock.withLock { current = try! Date(iso, strategy: .iso8601) }
    }
}

private final class LockedCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0

    var value: Int { lock.withLock { count } }
    func increment() { lock.withLock { count += 1 } }
    func incrementAndGet() -> Int {
        lock.withLock {
            count += 1
            return count
        }
    }
}

private final class AsyncGate: @unchecked Sendable {
    private let semaphore = DispatchSemaphore(value: 0)
    func wait() { _ = semaphore.wait(timeout: .now() + 5) }
    func open() { semaphore.signal() }
}

@MainActor
private func waitAsync(
    _ what: String,
    timeout: TimeInterval = 5,
    file: StaticString = #filePath,
    line: UInt = #line,
    _ condition: () -> Bool
) async {
    let deadline = Date.now.addingTimeInterval(timeout)
    while Date.now < deadline {
        if condition() { return }
        try? await Task.sleep(for: .milliseconds(10))
    }
    XCTFail("Timed out waiting for \(what)", file: file, line: line)
}

import AppKit
import Foundation
import Observation

/// Coordinates opt-in local-folder snapshots, daily scheduling, status tracking, and validated copy-restore.
@MainActor
@Observable
final class NoteBackupController {
    let library: NoteLibrary
    let preferences: TallyPreferences
    let retentionLimit: Int

    private(set) var isBackingUp = false
    private(set) var lastRestoreSummary: String?

    @ObservationIgnored private let store: NoteBackupStore
    @ObservationIgnored private let now: @Sendable () -> Date
    @ObservationIgnored private let calendar: Calendar
    @ObservationIgnored private let retryCooldown: TimeInterval
    @ObservationIgnored private let appVersion: String?
    @ObservationIgnored private var inFlightBackup: Task<Bool, Never>?
    @ObservationIgnored private var scheduleTask: Task<Void, Never>?
    @ObservationIgnored private var wakeTask: Task<Void, Never>?
    @ObservationIgnored private var wakeObserver: (any NSObjectProtocol)?
    @ObservationIgnored private var wakeNotifications: NotificationCenter?
    @ObservationIgnored private var lastAutomaticAttemptDate: Date?
    @ObservationIgnored private var destinationGeneration: UInt64 = 0
    @ObservationIgnored private var needsDueCheckAfterInFlight = false

    var isEnabled: Bool { preferences.backupEnabled }
    var isScheduling: Bool { scheduleTask != nil }
    var folderPath: String? { preferences.backupFolderPath }
    var hasFolder: Bool { preferences.backupFolderBookmark != nil || preferences.backupFolderPath != nil }
    var folderName: String? {
        folderPath.map { URL(fileURLWithPath: $0).lastPathComponent }
    }
    var lastSuccessDate: Date? { preferences.backupLastSuccessDate }
    var lastSuccessCount: Int? { preferences.backupLastSuccessCount }
    var lastFailureDate: Date? { preferences.backupLastFailureDate }
    var lastFailureMessage: String? { preferences.backupLastFailureMessage }

    init(
        library: NoteLibrary,
        preferences: TallyPreferences,
        store: NoteBackupStore = NoteBackupStore(),
        retentionLimit: Int = NoteBackupStore.defaultRetentionLimit,
        now: @escaping @Sendable () -> Date = { .now },
        calendar: Calendar = .current,
        retryCooldown: TimeInterval = 60 * 60,
        appVersion: String? = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
    ) {
        self.library = library
        self.preferences = preferences
        self.store = store
        self.retentionLimit = retentionLimit
        self.now = now
        self.calendar = calendar
        self.retryCooldown = retryCooldown
        self.appVersion = appVersion
    }

    deinit {
        scheduleTask?.cancel()
        wakeTask?.cancel()
        if let wakeObserver, let wakeNotifications {
            wakeNotifications.removeObserver(wakeObserver)
        }
    }

    /// Validates and persists a user-selected backup destination.
    /// Preserves last success status when re-picking the same folder (including after rename),
    /// and resets per-destination status when switching to a different folder.
    func chooseFolder(_ url: URL) throws {
        let canonical = url.resolvingSymlinksInPath().standardizedFileURL
        guard store.fileSystem.isDirectory(canonical) else {
            throw NoteBackupError.folderUnavailable(canonical.path)
        }
        guard !isInsideNotesDirectory(canonical) else {
            throw NoteBackupError.folderInsideNotesDirectory
        }
        let bookmark = try canonical.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
        let sameDestination = currentDestinationURL().map { isSameDestination(canonical, $0) } ?? false

        preferences.backupFolderBookmark = bookmark
        preferences.backupFolderPath = canonical.path
        preferences.backupLastFailureDate = nil
        preferences.backupLastFailureMessage = nil
        lastAutomaticAttemptDate = nil

        if !sameDestination {
            destinationGeneration &+= 1
            preferences.backupLastSuccessDate = nil
            preferences.backupLastSuccessCount = nil
            if isEnabled {
                if inFlightBackup != nil {
                    needsDueCheckAfterInFlight = true
                } else if isScheduling {
                    Task { [weak self] in
                        await self?.runAutomaticBackupIfDue()
                    }
                }
            }
        }
    }

    /// Clears the backup folder, resets per-destination status, and disables automatic backups.
    func clearFolder() {
        destinationGeneration &+= 1
        needsDueCheckAfterInFlight = false
        preferences.backupEnabled = false
        preferences.backupFolderBookmark = nil
        preferences.backupFolderPath = nil
        preferences.backupLastSuccessDate = nil
        preferences.backupLastSuccessCount = nil
        preferences.backupLastFailureDate = nil
        preferences.backupLastFailureMessage = nil
        lastAutomaticAttemptDate = nil
    }

    /// Enables or disables automatic daily backups. Enabling requires a selected folder.
    func setEnabled(_ enabled: Bool) {
        if enabled {
            guard hasFolder else { return }
            preferences.backupEnabled = true
            lastAutomaticAttemptDate = nil
        } else {
            preferences.backupEnabled = false
        }
    }

    /// Resolves the user-selected folder bookmark without mounting volumes or prompting UI.
    func resolveFolder() throws -> URL {
        guard hasFolder else { throw NoteBackupError.noFolderSelected }

        if let bookmark = preferences.backupFolderBookmark {
            var isStale = false
            if let resolved = try? URL(
                resolvingBookmarkData: bookmark,
                options: [.withoutUI, .withoutMounting],
                relativeTo: nil,
                bookmarkDataIsStale: &isStale
            ) {
                let canonical = resolved.resolvingSymlinksInPath().standardizedFileURL
                if store.fileSystem.isDirectory(canonical) {
                    guard !isInsideNotesDirectory(canonical) else {
                        throw NoteBackupError.folderInsideNotesDirectory
                    }
                    if isStale || preferences.backupFolderPath != canonical.path {
                        preferences.backupFolderPath = canonical.path
                        if let refreshed = try? canonical.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil) {
                            preferences.backupFolderBookmark = refreshed
                        }
                    }
                    return canonical
                }
            }
        }

        if let path = preferences.backupFolderPath {
            let fallback = URL(fileURLWithPath: path).resolvingSymlinksInPath().standardizedFileURL
            if store.fileSystem.isDirectory(fallback) {
                guard !isInsideNotesDirectory(fallback) else {
                    throw NoteBackupError.folderInsideNotesDirectory
                }
                if let refreshed = try? fallback.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil) {
                    preferences.backupFolderBookmark = refreshed
                }
                return fallback
            }
            throw NoteBackupError.folderUnavailable(path)
        }

        throw NoteBackupError.noFolderSelected
    }

    /// Opens the resolved backup folder in Finder when available.
    func revealFolderInFinder() {
        if let folder = try? resolveFolder() {
            NSWorkspace.shared.activateFileViewerSelecting([folder])
        }
    }

    /// Whether a daily automatic backup should run right now.
    func isAutomaticBackupDue() -> Bool {
        guard isEnabled, hasFolder, !isBackingUp else { return false }
        let currentTime = now()
        let today = calendar.startOfDay(for: currentTime)
        if let lastSuccess = preferences.backupLastSuccessDate,
           calendar.startOfDay(for: lastSuccess) >= today {
            return false
        }
        if let lastAttempt = lastAutomaticAttemptDate,
           calendar.isDate(lastAttempt, inSameDayAs: currentTime),
           currentTime.timeIntervalSince(lastAttempt) < retryCooldown {
            return false
        }
        return true
    }

    /// Starts launch, periodic, and post-wake checks for daily automatic backups.
    func keepBackupsCurrent(
        every interval: Duration = .seconds(60 * 60),
        afterWake delay: Duration = .seconds(10),
        notifications: NotificationCenter = NSWorkspace.shared.notificationCenter
    ) {
        stopScheduling()
        wakeNotifications = notifications

        scheduleTask = Task { [weak self] in
            // Run an immediate check on launch so a missed day is caught right away.
            await self?.runAutomaticBackupIfDue()
            while !Task.isCancelled {
                try? await Task.sleep(for: interval)
                guard !Task.isCancelled, let self else { return }
                await self.runAutomaticBackupIfDue()
            }
        }

        wakeObserver = notifications.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.wakeTask?.cancel()
                self.wakeTask = Task { [weak self] in
                    try? await Task.sleep(for: delay)
                    guard !Task.isCancelled else { return }
                    await self?.runAutomaticBackupIfDue()
                }
            }
        }
    }

    func stopScheduling() {
        scheduleTask?.cancel()
        scheduleTask = nil
        wakeTask?.cancel()
        wakeTask = nil
        if let wakeObserver, let wakeNotifications {
            wakeNotifications.removeObserver(wakeObserver)
        }
        wakeObserver = nil
        wakeNotifications = nil
    }

    @discardableResult
    func runAutomaticBackupIfDue() async -> Bool {
        guard isAutomaticBackupDue() else { return false }
        lastAutomaticAttemptDate = now()
        return await performBackup()
    }

    @discardableResult
    func backupNow() async -> Bool {
        await performBackup()
    }

    /// Lists completed Tally-owned snapshots in the currently selected backup folder.
    func listSnapshots() async throws -> [BackupSnapshotEntry] {
        let folder = try resolveFolder()
        let store = store
        return try await Task.detached(priority: .userInitiated) {
            try store.listSnapshots(in: folder)
        }.value
    }

    /// Reads and validates a snapshot file, legacy note file, or legacy `Notes/` folder off the main actor.
    func inspectSnapshot(at url: URL) async throws -> LoadedBackupSnapshot {
        let store = store
        return try await Task.detached(priority: .userInitiated) {
            try store.loadAndValidate(from: url)
        }.value
    }

    /// Restores validated notes as new copies in `NoteLibrary` without overwriting current notes.
    @discardableResult
    func restoreSnapshot(_ snapshot: LoadedBackupSnapshot) throws -> [TallyNote] {
        let restored = try library.restoreCopies(from: snapshot.notes)
        let noun = restored.count == 1 ? "notepad" : "notepads"
        lastRestoreSummary = "Restored \(restored.count) \(noun) as new copies."
        return restored
    }

    // MARK: - Execution

    private func performBackup() async -> Bool {
        guard inFlightBackup == nil else { return false }
        isBackingUp = true
        let generation = destinationGeneration

        let task = Task<Bool, Never> { @MainActor in
            let timestamp = now()
            do {
                library.retrySaves()
                if let folderError = library.folderError {
                    throw NoteBackupError.libraryUnreadable(folderError)
                }
                if library.unreadableCount > 0 {
                    throw NoteBackupError.incompleteLibrary(library.unreadableCount)
                }
                let records = library.backupRecords()
                let folder = try resolveFolder()
                let store = store
                let retentionLimit = retentionLimit
                let appVersion = appVersion

                let entry = try await Task.detached(priority: .utility) {
                    try store.writeSnapshot(
                        notes: records,
                        createdAt: timestamp,
                        appVersion: appVersion,
                        to: folder,
                        retentionLimit: retentionLimit
                    )
                }.value

                guard generation == destinationGeneration else { return false }
                preferences.backupLastSuccessDate = entry.createdAt
                preferences.backupLastSuccessCount = entry.noteCount
                preferences.backupLastFailureDate = nil
                preferences.backupLastFailureMessage = nil
                return true
            } catch {
                guard generation == destinationGeneration else { return false }
                preferences.backupLastFailureDate = timestamp
                preferences.backupLastFailureMessage = error.localizedDescription
                return false
            }
        }

        inFlightBackup = task
        let result = await task.value
        inFlightBackup = nil
        isBackingUp = false

        if needsDueCheckAfterInFlight {
            needsDueCheckAfterInFlight = false
            if isEnabled && hasFolder {
                Task { [weak self] in
                    await self?.runAutomaticBackupIfDue()
                }
            }
        }
        return result
    }

    private func currentDestinationURL() -> URL? {
        if let bookmark = preferences.backupFolderBookmark {
            var isStale = false
            if let resolved = try? URL(
                resolvingBookmarkData: bookmark,
                options: [.withoutUI, .withoutMounting],
                relativeTo: nil,
                bookmarkDataIsStale: &isStale
            ) {
                return resolved.resolvingSymlinksInPath().standardizedFileURL
            }
        }
        return preferences.backupFolderPath.map {
            URL(fileURLWithPath: $0).resolvingSymlinksInPath().standardizedFileURL
        }
    }

    private func isSameDestination(_ lhs: URL, _ rhs: URL) -> Bool {
        if lhs.resolvingSymlinksInPath().standardizedFileURL == rhs.resolvingSymlinksInPath().standardizedFileURL {
            return true
        }
        guard let lhsID = try? lhs.resourceValues(forKeys: [.fileResourceIdentifierKey]).fileResourceIdentifier,
              let rhsID = try? rhs.resourceValues(forKeys: [.fileResourceIdentifierKey]).fileResourceIdentifier else {
            return false
        }
        return lhsID.isEqual(rhsID)
    }

    private func isInsideNotesDirectory(_ candidate: URL) -> Bool {
        let notesPath = library.folder.resolvingSymlinksInPath().standardizedFileURL.path
        let candidatePath = candidate.resolvingSymlinksInPath().standardizedFileURL.path
        return candidatePath == notesPath || candidatePath.hasPrefix(notesPath + "/")
    }
}

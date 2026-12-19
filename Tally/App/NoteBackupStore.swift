import Foundation

/// A single note captured in a backup snapshot or read from a legacy Tally note file.
struct NoteBackupRecord: Codable, Equatable, Sendable {
    let version: Int
    let id: UUID
    let created: Date
    let modified: Date?
    let title: String
    let text: String

    init(version: Int = 1, id: UUID, created: Date, modified: Date? = nil, title: String, text: String) {
        self.version = version
        self.id = id
        self.created = created
        self.modified = modified
        self.title = title
        self.text = text
    }

    private enum CodingKeys: String, CodingKey {
        case version, id, created, modified, title, text
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        version = try container.decode(Int.self, forKey: .version)
        id = try container.decode(UUID.self, forKey: .id)
        created = try BackupDateCoding.decode(from: container, forKey: .created)
        modified = try BackupDateCoding.decodeIfPresent(from: container, forKey: .modified)
        title = try container.decode(String.self, forKey: .title)
        text = try container.decode(String.self, forKey: .text)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(version, forKey: .version)
        try container.encode(id, forKey: .id)
        try container.encode(BackupDateCoding.encode(created), forKey: .created)
        if let modified {
            try container.encode(BackupDateCoding.encode(modified), forKey: .modified)
        }
        try container.encode(title, forKey: .title)
        try container.encode(text, forKey: .text)
    }
}

/// Self-contained JSON snapshot owned by Tally.
struct NoteBackupSnapshot: Codable, Equatable, Sendable {
    static let formatIdentifier = "tally.note-backup"
    static let currentVersion = 1

    let format: String
    let version: Int
    let createdAt: Date
    let appVersion: String?
    let notes: [NoteBackupRecord]

    init(
        format: String = NoteBackupSnapshot.formatIdentifier,
        version: Int = NoteBackupSnapshot.currentVersion,
        createdAt: Date,
        appVersion: String?,
        notes: [NoteBackupRecord]
    ) {
        self.format = format
        self.version = version
        self.createdAt = createdAt
        self.appVersion = appVersion
        self.notes = notes
    }

    private enum CodingKeys: String, CodingKey {
        case format, version, createdAt, appVersion, notes
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        format = try container.decode(String.self, forKey: .format)
        version = try container.decode(Int.self, forKey: .version)
        createdAt = try BackupDateCoding.decode(from: container, forKey: .createdAt)
        appVersion = try container.decodeIfPresent(String.self, forKey: .appVersion)
        notes = try container.decode([NoteBackupRecord].self, forKey: .notes)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(format, forKey: .format)
        try container.encode(version, forKey: .version)
        try container.encode(BackupDateCoding.encode(createdAt), forKey: .createdAt)
        try container.encodeIfPresent(appVersion, forKey: .appVersion)
        try container.encode(notes, forKey: .notes)
    }
}

/// Summary of a completed Tally-owned snapshot stored in a backup folder.
struct BackupSnapshotEntry: Identifiable, Equatable, Sendable {
    let url: URL
    let createdAt: Date
    let noteCount: Int
    let appVersion: String?

    var id: URL { url }
}

/// Validated notes ready to restore as new copies.
struct LoadedBackupSnapshot: Identifiable, Equatable, Sendable {
    enum SourceKind: Equatable, Sendable {
        case snapshot
        case legacyNoteFile
        case legacyNotesFolder
    }

    let url: URL
    let sourceKind: SourceKind
    let createdAt: Date
    let notes: [NoteBackupRecord]

    var id: URL { url }
}

enum NoteBackupError: LocalizedError, Equatable, Sendable {
    case noFolderSelected
    case folderUnavailable(String)
    case folderInsideNotesDirectory
    case libraryUnreadable(String)
    case incompleteLibrary(Int)
    case emptySnapshot
    case unsupportedFormat
    case unsupportedVersion(Int)
    case corruptedSnapshot(String)
    case writeFailed(String)
    case restoreFailed(String)

    var errorDescription: String? {
        switch self {
        case .noFolderSelected:
            return "Choose a backup folder first."
        case .folderUnavailable(let path):
            return "Backup folder is unavailable (\(URL(fileURLWithPath: path).lastPathComponent))."
        case .folderInsideNotesDirectory:
            return "Choose a folder outside Tally’s Notes folder."
        case .libraryUnreadable(let detail):
            return "Couldn’t read Tally’s Notes folder (\(detail)). Existing backups were kept."
        case .incompleteLibrary(let count):
            let noun = count == 1 ? "notepad" : "notepads"
            return "\(count) \(noun) in Tally’s Notes folder couldn’t be opened. Backups are paused so existing snapshots stay complete."
        case .emptySnapshot:
            return "This backup contains no notepads to restore."
        case .unsupportedFormat:
            return "This item isn’t a recognized Tally backup."
        case .unsupportedVersion(let version):
            return "This backup uses a newer format (version \(version)) that this version of Tally can’t read."
        case .corruptedSnapshot(let detail):
            return "This backup couldn’t be validated: \(detail)"
        case .writeFailed(let detail):
            return "Couldn’t write the backup: \(detail)"
        case .restoreFailed(let detail):
            return "Couldn’t restore the backup: \(detail)"
        }
    }
}

/// File operations injected into `NoteBackupStore`. Production uses `NSFileCoordinator`
/// so reads, atomic writes, and pruning cooperate with iCloud Drive and Dropbox.
struct NoteBackupFileSystem: Sendable {
    var isDirectory: @Sendable (URL) -> Bool
    var isRegularNonLinkFile: @Sendable (URL) -> Bool
    var fileExists: @Sendable (URL) -> Bool
    var listDirectory: @Sendable (URL) throws -> [URL]
    var readData: @Sendable (URL) throws -> Data
    var writeData: @Sendable (Data, URL) throws -> Void
    var moveItem: @Sendable (URL, URL) throws -> Void
    var removeItem: @Sendable (URL) throws -> Void
    var modificationDate: @Sendable (URL) -> Date?

    static let live = NoteBackupFileSystem(
        isDirectory: { url in
            var isDir: ObjCBool = false
            return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) && isDir.boolValue
        },
        isRegularNonLinkFile: { url in
            // Use lstat-backed attributes plus resource values to reject both POSIX symlinks and Finder aliases.
            guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
                  attributes[.type] as? FileAttributeType == .typeRegular,
                  let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .isAliasFileKey]),
                  values.isRegularFile == true,
                  values.isSymbolicLink != true,
                  values.isAliasFile != true else {
                return false
            }
            return true
        },
        fileExists: { url in
            FileManager.default.fileExists(atPath: url.path)
        },
        listDirectory: { url in
            try Self.coordinatedRead(at: url) { coordinated in
                try FileManager.default.contentsOfDirectory(
                    at: coordinated,
                    includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey, .isAliasFileKey, .contentModificationDateKey],
                    options: []
                )
            }
        },
        readData: { url in
            try Self.coordinatedRead(at: url) { coordinated in
                try Data(contentsOf: coordinated)
            }
        },
        writeData: { data, url in
            try data.write(to: url, options: .withoutOverwriting)
        },
        moveItem: { source, destination in
            try Self.coordinatedWrite(at: destination, options: .forReplacing) { coordinated in
                try FileManager.default.moveItem(at: source, to: coordinated)
            }
        },
        removeItem: { url in
            try Self.coordinatedWrite(at: url, options: .forDeleting) { coordinated in
                try FileManager.default.removeItem(at: coordinated)
            }
        },
        modificationDate: { url in
            try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
        }
    )

    private static func coordinatedRead<T>(at url: URL, _ body: (URL) throws -> T) throws -> T {
        var coordinationError: NSError?
        var result: Result<T, Error>?
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &coordinationError) { coordinated in
            result = Result { try body(coordinated) }
        }
        if let coordinationError { throw coordinationError }
        guard let result else { throw CocoaError(.fileReadUnknown) }
        return try result.get()
    }

    private static func coordinatedWrite(at url: URL, options: NSFileCoordinator.WritingOptions, _ body: (URL) throws -> Void) throws {
        var coordinationError: NSError?
        var innerError: Error?
        NSFileCoordinator().coordinate(writingItemAt: url, options: options, error: &coordinationError) { coordinated in
            do {
                try body(coordinated)
            } catch {
                innerError = error
            }
        }
        if let coordinationError { throw coordinationError }
        if let innerError { throw innerError }
    }
}

/// Writes, prunes, lists, and validates Tally note backups.
struct NoteBackupStore: Sendable {
    static let defaultRetentionLimit = 10
    static let filenamePrefix = "tally-backup-"
    static let filenameExtension = "json"

    let fileSystem: NoteBackupFileSystem

    init(fileSystem: NoteBackupFileSystem = .live) {
        self.fileSystem = fileSystem
    }

    /// Writes a completed snapshot atomically, then prunes older Tally-owned snapshots beyond `retentionLimit`.
    func writeSnapshot(
        notes: [NoteBackupRecord],
        createdAt: Date,
        appVersion: String?,
        to folder: URL,
        retentionLimit: Int = NoteBackupStore.defaultRetentionLimit
    ) throws -> BackupSnapshotEntry {
        let folder = folder.resolvingSymlinksInPath().standardizedFileURL
        guard fileSystem.isDirectory(folder) else {
            throw NoteBackupError.folderUnavailable(folder.path)
        }
        guard !notes.isEmpty else {
            throw NoteBackupError.emptySnapshot
        }

        let snapshot = NoteBackupSnapshot(
            createdAt: createdAt,
            appVersion: appVersion,
            notes: notes
        )
        let data: Data
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            data = try encoder.encode(snapshot)
        } catch {
            throw NoteBackupError.writeFailed(error.localizedDescription)
        }

        let finalURL = uniqueSnapshotURL(in: folder, createdAt: createdAt)
        // Dot-prefixed .nosync keeps staging files hidden from Finder and skipped by iCloud Drive.
        let stagingURL = folder.appending(path: ".tally-backup-\(UUID().uuidString).tmp.nosync")

        do {
            try fileSystem.writeData(data, stagingURL)
            let stagedData = try fileSystem.readData(stagingURL)
            let verified = try validateSnapshotData(stagedData)
            guard verified.notes.count == notes.count else {
                throw NoteBackupError.writeFailed("Staged snapshot failed verification.")
            }
            try fileSystem.moveItem(stagingURL, finalURL)
        } catch {
            if fileSystem.fileExists(stagingURL) {
                try? fileSystem.removeItem(stagingURL)
            }
            if let backupError = error as? NoteBackupError {
                throw backupError
            }
            throw NoteBackupError.writeFailed(error.localizedDescription)
        }

        let createdEntry = BackupSnapshotEntry(
            url: finalURL,
            createdAt: createdAt,
            noteCount: notes.count,
            appVersion: appVersion
        )

        if retentionLimit > 0 {
            pruneExcessSnapshots(in: folder, keepingAtMost: retentionLimit, preserving: finalURL)
        }

        return createdEntry
    }

    /// Lists completed Tally-owned regular snapshot files directly inside `folder`, newest first.
    func listSnapshots(in folder: URL) throws -> [BackupSnapshotEntry] {
        let canonicalFolder = folder.resolvingSymlinksInPath().standardizedFileURL
        guard fileSystem.isDirectory(canonicalFolder) else {
            throw NoteBackupError.folderUnavailable(canonicalFolder.path)
        }
        let items = try fileSystem.listDirectory(canonicalFolder)
        var seen = Set<URL>()
        var entries: [BackupSnapshotEntry] = []
        for rawItem in items {
            guard let item = ownedRegularSnapshotURL(for: rawItem, in: canonicalFolder),
                  seen.insert(item).inserted,
                  let data = try? fileSystem.readData(item),
                  let snapshot = try? validateSnapshotData(data) else {
                continue
            }
            entries.append(BackupSnapshotEntry(
                url: item,
                createdAt: snapshot.createdAt,
                noteCount: snapshot.notes.count,
                appVersion: snapshot.appVersion
            ))
        }
        return entries.sorted(by: Self.isNewerEntry)
    }

    /// Validates a backup snapshot file, a legacy single Tally note file, or a legacy Tally `Notes/` folder.
    func loadAndValidate(from url: URL) throws -> LoadedBackupSnapshot {
        if fileSystem.isDirectory(url) {
            return try loadLegacyNotesFolder(at: url)
        }
        let data: Data
        do {
            data = try fileSystem.readData(url)
        } catch {
            throw NoteBackupError.corruptedSnapshot(error.localizedDescription)
        }

        // Distinguish snapshot envelopes from legacy single-note records by the presence of `format`.
        if let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           object["format"] != nil {
            let snapshot = try validateSnapshotData(data)
            return LoadedBackupSnapshot(
                url: url,
                sourceKind: .snapshot,
                createdAt: snapshot.createdAt,
                notes: snapshot.notes
            )
        }

        let record = try decodeLegacyNoteRecord(from: data)
        return LoadedBackupSnapshot(
            url: url,
            sourceKind: .legacyNoteFile,
            createdAt: fileSystem.modificationDate(url) ?? record.created,
            notes: [record]
        )
    }

    // MARK: - Helpers

    private func isCandidateSnapshotFile(_ url: URL) -> Bool {
        let name = url.lastPathComponent
        return !name.hasPrefix(".")
            && name.hasPrefix(Self.filenamePrefix)
            && url.pathExtension == Self.filenameExtension
    }

    private func uniqueSnapshotURL(in folder: URL, createdAt: Date) -> URL {
        let stamp = Self.filenameTimestamp(for: createdAt)
        var candidate = folder.appending(path: "\(Self.filenamePrefix)\(stamp).\(Self.filenameExtension)")
        var suffix = 2
        while fileSystem.fileExists(candidate) {
            candidate = folder.appending(path: "\(Self.filenamePrefix)\(stamp)-\(suffix).\(Self.filenameExtension)")
            suffix += 1
        }
        return candidate
    }

    private func ownedRegularSnapshotURL(for rawItem: URL, in canonicalFolder: URL) -> URL? {
        guard isCandidateSnapshotFile(rawItem) else { return nil }
        let parent = rawItem.deletingLastPathComponent().resolvingSymlinksInPath().standardizedFileURL
        guard parent == canonicalFolder else { return nil }
        let directURL = canonicalFolder.appending(path: rawItem.lastPathComponent).standardizedFileURL
        guard fileSystem.isRegularNonLinkFile(directURL),
              directURL.resolvingSymlinksInPath().standardizedFileURL == directURL else {
            return nil
        }
        return directURL
    }

    private func pruneExcessSnapshots(in folder: URL, keepingAtMost limit: Int, preserving newestURL: URL) {
        let canonicalFolder = folder.resolvingSymlinksInPath().standardizedFileURL
        guard let snapshots = try? listSnapshots(in: canonicalFolder), snapshots.count > limit else { return }
        let protected = newestURL.resolvingSymlinksInPath().standardizedFileURL
        let hasProtected = snapshots.contains { $0.url == protected }
        // Reserve one slot for the just-written snapshot even if a clock rollback sorts it behind newer files.
        let otherLimit = hasProtected ? max(0, limit - 1) : limit
        var otherKept = 0
        for entry in snapshots {
            if entry.url == protected {
                continue
            }
            if otherKept < otherLimit {
                otherKept += 1
            } else {
                // Recheck link status and folder containment immediately before removal.
                guard ownedRegularSnapshotURL(for: entry.url, in: canonicalFolder) == entry.url else {
                    continue
                }
                try? fileSystem.removeItem(entry.url)
            }
        }
    }

    private func validateSnapshotData(_ data: Data) throws -> NoteBackupSnapshot {
        struct EnvelopeHeader: Decodable {
            let format: String
            let version: Int
        }

        let header: EnvelopeHeader
        do {
            header = try JSONDecoder().decode(EnvelopeHeader.self, from: data)
        } catch {
            throw NoteBackupError.corruptedSnapshot("Invalid backup header.")
        }

        guard header.format == NoteBackupSnapshot.formatIdentifier else {
            throw NoteBackupError.unsupportedFormat
        }
        guard header.version == NoteBackupSnapshot.currentVersion else {
            throw NoteBackupError.unsupportedVersion(header.version)
        }

        let snapshot: NoteBackupSnapshot
        do {
            snapshot = try JSONDecoder().decode(NoteBackupSnapshot.self, from: data)
        } catch {
            throw NoteBackupError.corruptedSnapshot(error.localizedDescription)
        }

        guard !snapshot.notes.isEmpty else {
            throw NoteBackupError.emptySnapshot
        }

        var seenIDs = Set<UUID>()
        for note in snapshot.notes {
            try validateNoteRecord(note)
            guard seenIDs.insert(note.id).inserted else {
                throw NoteBackupError.corruptedSnapshot("Duplicate notepad identifier found.")
            }
        }
        return snapshot
    }

    private func loadLegacyNotesFolder(at folder: URL) throws -> LoadedBackupSnapshot {
        let items: [URL]
        do {
            items = try fileSystem.listDirectory(folder)
        } catch {
            throw NoteBackupError.corruptedSnapshot(error.localizedDescription)
        }

        let jsonFiles = items.filter { !$0.lastPathComponent.hasPrefix(".") && $0.pathExtension == "json" }
        guard !jsonFiles.isEmpty else {
            throw NoteBackupError.unsupportedFormat
        }

        var records: [NoteBackupRecord] = []
        var latestDate: Date?
        for file in jsonFiles {
            guard let expectedID = UUID(uuidString: file.deletingPathExtension().lastPathComponent),
                  file.lastPathComponent == "\(expectedID.uuidString).json" else {
                throw NoteBackupError.unsupportedFormat
            }
            let data: Data
            do {
                data = try fileSystem.readData(file)
            } catch {
                throw NoteBackupError.corruptedSnapshot(error.localizedDescription)
            }
            let record = try decodeLegacyNoteRecord(from: data)
            guard record.id == expectedID else {
                throw NoteBackupError.corruptedSnapshot("Notepad identifier does not match \(file.lastPathComponent).")
            }
            if let modified = fileSystem.modificationDate(file) {
                latestDate = latestDate.map { max($0, modified) } ?? modified
            }
            records.append(record)
        }

        records.sort {
            if $0.created == $1.created { return $0.id.uuidString < $1.id.uuidString }
            return $0.created < $1.created
        }
        let createdAt = latestDate ?? records.map(\.created).max() ?? .now
        return LoadedBackupSnapshot(
            url: folder,
            sourceKind: .legacyNotesFolder,
            createdAt: createdAt,
            notes: records
        )
    }

    private func decodeLegacyNoteRecord(from data: Data) throws -> NoteBackupRecord {
        let record: NoteBackupRecord
        do {
            record = try JSONDecoder().decode(NoteBackupRecord.self, from: data)
        } catch {
            throw NoteBackupError.unsupportedFormat
        }
        try validateNoteRecord(record)
        return record
    }

    private func validateNoteRecord(_ record: NoteBackupRecord) throws {
        guard record.version == 1 else {
            throw NoteBackupError.unsupportedVersion(record.version)
        }
        guard !record.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw NoteBackupError.corruptedSnapshot("A notepad has an empty title.")
        }
    }

    private static func isNewerEntry(_ lhs: BackupSnapshotEntry, _ rhs: BackupSnapshotEntry) -> Bool {
        if lhs.createdAt != rhs.createdAt { return lhs.createdAt > rhs.createdAt }
        return lhs.url.lastPathComponent > rhs.url.lastPathComponent
    }

    private static func filenameTimestamp(for date: Date) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let c = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        return String(
            format: "%04d-%02d-%02dT%02d-%02d-%02dZ",
            c.year ?? 0, c.month ?? 0, c.day ?? 0, c.hour ?? 0, c.minute ?? 0, c.second ?? 0
        )
    }
}

private enum BackupDateCoding {
    static func encode(_ date: Date) -> String {
        Date.ISO8601FormatStyle(includingFractionalSeconds: true).format(date)
    }

    static func decode<K: CodingKey>(from container: KeyedDecodingContainer<K>, forKey key: K) throws -> Date {
        if let string = try? container.decode(String.self, forKey: key) {
            if let date = parseISO8601(string) { return date }
            throw DecodingError.dataCorruptedError(forKey: key, in: container, debugDescription: "Invalid ISO-8601 date: \(string)")
        }
        if let timestamp = try? container.decode(Double.self, forKey: key) {
            return Date(timeIntervalSinceReferenceDate: timestamp)
        }
        throw DecodingError.typeMismatch(
            Date.self,
            DecodingError.Context(codingPath: container.codingPath + [key], debugDescription: "Expected ISO-8601 string or numeric timestamp")
        )
    }

    static func decodeIfPresent<K: CodingKey>(from container: KeyedDecodingContainer<K>, forKey key: K) throws -> Date? {
        guard container.contains(key), (try? container.decodeNil(forKey: key)) != true else { return nil }
        return try decode(from: container, forKey: key)
    }

    private static func parseISO8601(_ string: String) -> Date? {
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = fractional.date(from: string) { return date }
        let whole = ISO8601DateFormatter()
        whole.formatOptions = [.withInternetDateTime]
        return whole.date(from: string)
    }
}

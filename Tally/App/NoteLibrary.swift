import Foundation
import Observation

@MainActor
@Observable
final class TallyNote: Identifiable {
    nonisolated let id: UUID
    fileprivate let created: Date
    fileprivate(set) var title: String
    fileprivate(set) var text: String
    /// Last time this Mac saved the note; restored from the file, so it orders the notes menu.
    fileprivate(set) var modified: Date
    @ObservationIgnored let undoManager: UndoManager = {
        let manager = UndoManager()
        manager.groupsByEvent = false
        manager.levelsOfUndo = 100
        return manager
    }()

    fileprivate init(id: UUID = UUID(), created: Date = .now, modified: Date? = nil, title: String, text: String = "") {
        self.id = id
        self.created = created
        self.modified = modified ?? created
        self.title = title
        self.text = text
    }
}

@MainActor
@Observable
final class NoteLibrary {
    private(set) var notes: [TallyNote] = []
    private(set) var selectedID: UUID?
    private(set) var unreadableCount = 0
    private(set) var folderError: String?
    private(set) var saveError: String?
    private(set) var deleteError: String?

    private var dirty: Set<UUID> = []
    private let defaults: UserDefaults
    private let discard: (URL) throws -> Void
    let folder: URL

    var selected: TallyNote? { notes.first { $0.id == selectedID } }
    var hasUnsavedNotes: Bool { !dirty.isEmpty }

    /// Notes in the order the notes dropdown lists them: most recently saved first.
    var recentNotes: [TallyNote] { notes.sorted(by: Self.isMoreRecent) }

    nonisolated static func isMoreRecent(_ a: (id: UUID, modified: Date), _ b: (id: UUID, modified: Date)) -> Bool {
        if a.modified != b.modified { return a.modified > b.modified }
        return a.id.uuidString < b.id.uuidString
    }

    private static func isMoreRecent(_ a: TallyNote, _ b: TallyNote) -> Bool {
        isMoreRecent((a.id, a.modified), (b.id, b.modified))
    }

    /// Moves a deleted note's file to the user's Trash so it can be recovered.
    nonisolated static func moveToTrash(_ url: URL) throws {
        try FileManager.default.trashItem(at: url, resultingItemURL: nil)
    }

    /// `discard` removes a deleted note's file; tests pass a closure that keeps the real Trash untouched.
    init(root: URL, defaults: UserDefaults, discard: @escaping (URL) throws -> Void = NoteLibrary.moveToTrash) {
        self.defaults = defaults
        self.discard = discard
        folder = root.appending(path: "Notes", directoryHint: .isDirectory)
        restore()
        let previous = defaults.string(forKey: "selectedNote").flatMap(UUID.init(uuidString:))
        if let previous, notes.contains(where: { $0.id == previous }) {
            select(previous)
        } else if let first = notes.first {
            select(first.id)
        } else if folderError == nil && unreadableCount == 0 {
            create()
        }
    }

    @discardableResult
    func create() -> TallyNote {
        let titles = Set(notes.map(\.title))
        var title = "Untitled"
        var suffix = 2
        while titles.contains(title) {
            title = "Untitled \(suffix)"
            suffix += 1
        }
        let note = TallyNote(title: title)
        notes.append(note)
        save(note)
        select(note.id)
        return note
    }

    func select(_ id: UUID) {
        guard id != selectedID, notes.contains(where: { $0.id == id }) else { return }
        selectedID = id
        defaults.set(id.uuidString, forKey: "selectedNote")
    }

    /// Deletes a note and its file. Deleting the current note selects the most recent remaining
    /// note; deleting the only note leaves a fresh empty one so a notepad is always open.
    @discardableResult
    func delete(_ id: UUID) -> Bool {
        guard let index = notes.firstIndex(where: { $0.id == id }) else { return false }
        let file = fileURL(for: id)
        do {
            if FileManager.default.fileExists(atPath: file.path) { try discard(file) }
        } catch {
            deleteError = error.localizedDescription
            return false
        }
        deleteError = nil
        let wasSelected = selectedID == id
        notes.remove(at: index)
        dirty.remove(id)
        if dirty.isEmpty, saveError != nil { saveError = nil }
        if wasSelected {
            selectedID = nil
            if let next = recentNotes.first {
                select(next.id)
            } else {
                create()
            }
        }
        return true
    }

    func rename(_ note: TallyNote, to title: String) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, note.title != trimmed else { return }
        note.title = trimmed
        note.modified = .now
        save(note)
    }

    func edit(_ note: TallyNote, text: String) {
        guard !note.text.utf16.elementsEqual(text.utf16) else { return }
        note.text = text
        note.modified = .now
        save(note)
    }

    func retrySaves() {
        for note in notes where dirty.contains(note.id) {
            save(note)
        }
    }

    private func save(_ note: TallyNote) {
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let record = Record(version: 1, id: note.id, created: note.created, title: note.title, text: note.text)
            let data = try JSONEncoder().encode(record)
            try data.write(to: fileURL(for: note.id), options: .atomic)
            if dirty.contains(note.id) { dirty.remove(note.id) }
            if dirty.isEmpty, saveError != nil { saveError = nil }
        } catch {
            dirty.insert(note.id)
            saveError = error.localizedDescription
        }
    }

    private func restore() {
        let files: [URL]
        do {
            files = try FileManager.default.contentsOfDirectory(
                at: folder, includingPropertiesForKeys: [.contentModificationDateKey]
            )
        } catch CocoaError.fileReadNoSuchFile {
            return
        } catch {
            folderError = error.localizedDescription
            return
        }

        let decoder = JSONDecoder()
        var recovered: [TallyNote] = []
        for file in files where file.pathExtension == "json" {
            guard let id = UUID(uuidString: file.deletingPathExtension().lastPathComponent),
                  let data = try? Data(contentsOf: file),
                  let record = try? decoder.decode(Record.self, from: data),
                  record.version == 1, record.id == id, file.lastPathComponent == fileURL(for: id).lastPathComponent else {
                unreadableCount += 1
                continue
            }
            let modified = try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
            recovered.append(TallyNote(
                id: record.id, created: record.created, modified: modified, title: record.title, text: record.text
            ))
        }
        notes = recovered.sorted {
            if $0.created == $1.created { return $0.id.uuidString < $1.id.uuidString }
            return $0.created < $1.created
        }
    }

    private func fileURL(for id: UUID) -> URL { folder.appending(path: "\(id.uuidString).json") }

    private struct Record: Codable {
        let version: Int
        let id: UUID
        let created: Date
        let title: String
        let text: String
    }
}

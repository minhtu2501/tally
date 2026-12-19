import AppKit
import SwiftUI

@MainActor
struct TallyScenes: Scene {
    private static let workspaceID = "tally-notepads"

    enum WorkspaceWindow: String, Codable {
        case notepads
    }

    @State private var workspace: TallyWorkspace

    init() {
        self.init(
            root: URL.applicationSupportDirectory.appending(path: "Tally", directoryHint: .isDirectory),
            defaults: .standard
        )
    }

    init(root: URL, defaults: UserDefaults) {
        _workspace = State(initialValue: TallyWorkspace(root: root, defaults: defaults))
    }

    var body: some Scene {
        // A WindowGroup lets the menu-bar app keep running with no visible windows.
        WindowGroup("Tally", id: Self.workspaceID, for: WorkspaceWindow.self) { _ in
            TallyWindow(workspace: workspace)
        } defaultValue: {
            .notepads
        }
        .defaultSize(width: 940, height: 600)
        .windowResizability(.contentMinSize)
        .commands { TallyCommands(workspace: workspace) }

        Settings {
            TallySettings(workspace: workspace)
        }
    }

    static func openWorkspace(with openWindow: OpenWindowAction) {
        openWindow(id: workspaceID, value: WorkspaceWindow.notepads)
    }
}

private struct TallyCommands: Commands {
    let workspace: TallyWorkspace

    private var deleteTitle: String {
        workspace.library.selected.map { "Delete “\($0.title)”…" } ?? "Delete Notepad…"
    }

    var body: some Commands {
        CommandGroup(after: .appInfo) {
            Button("Check for Updates…") {
                workspace.checkForUpdatesManually()
            }
        }
        CommandGroup(replacing: .newItem) {
            Button("New Notepad") {
                workspace.library.create()
                workspace.showWindow()
            }
            .keyboardShortcut("n")
        }
        CommandGroup(replacing: .importExport) {
            Button(NoteExportFormat.plainText.exportActionTitle) {
                guard !workspace.isRecordingShortcut else { return }
                workspace.exportCurrentNote(format: .plainText)
            }
            .keyboardShortcut("e", modifiers: [.command, .shift])
            .disabled(!workspace.canExportCurrentNote || workspace.isRecordingShortcut)
            Button(NoteExportFormat.markdown.exportActionTitle) {
                guard !workspace.isRecordingShortcut else { return }
                workspace.exportCurrentNote(format: .markdown)
            }
            .keyboardShortcut("e", modifiers: [.command, .shift, .option])
            .disabled(!workspace.canExportCurrentNote || workspace.isRecordingShortcut)
            Button(workspace.exportPNGActionTitle) {
                guard !workspace.isRecordingShortcut else { return }
                workspace.exportCurrentNoteAsPNG()
            }
            .disabled(!workspace.canExportCurrentNote || workspace.isRecordingShortcut)
        }
        CommandMenu("Notepads") {
            Button("Search All Notepads…") {
                workspace.showSearch()
            }
            .keyboardShortcut("f", modifiers: [.command, .shift])
            Divider()
            // ⌘1–⌘9 follow the notes dropdown: most recently edited first.
            let recent = Array(workspace.library.recentNotes.prefix(NoteShortcuts.digits.count))
            ForEach(Array(recent.enumerated()), id: \.element.id) { index, note in
                Toggle(note.title, isOn: Binding(
                    get: { workspace.library.selectedID == note.id },
                    set: { _ in workspace.selectNote(digit: index + 1) }
                ))
                .keyboardShortcut(NoteShortcuts.keyEquivalent(for: index + 1))
            }
            Divider()
            Button(deleteTitle) {
                if let id = workspace.library.selectedID { workspace.requestDelete(id) }
            }
            .disabled(workspace.library.selected == nil)
            Divider()
            Button("Restore from Backup…") {
                workspace.showRestore()
            }
        }
        CommandGroup(after: .pasteboard) {
            Divider()
            Button(NoteExportFormat.plainText.copyActionTitle) {
                guard !workspace.isRecordingShortcut else { return }
                workspace.copyCurrentNote(format: .plainText)
            }
            .keyboardShortcut("c", modifiers: [.command, .shift])
            .disabled(!workspace.canExportCurrentNote || workspace.isRecordingShortcut)
            Button(NoteExportFormat.markdown.copyActionTitle) {
                guard !workspace.isRecordingShortcut else { return }
                workspace.copyCurrentNote(format: .markdown)
            }
            .keyboardShortcut("c", modifiers: [.command, .shift, .option])
            .disabled(!workspace.canExportCurrentNote || workspace.isRecordingShortcut)
            Button(workspace.copyImageActionTitle) {
                guard !workspace.isRecordingShortcut else { return }
                workspace.copyCurrentNoteAsImage()
            }
            .disabled(!workspace.canExportCurrentNote || workspace.isRecordingShortcut)
            Divider()
            Button("Insert Default Currency") { workspace.insertCurrency() }
        }
        CommandGroup(replacing: .undoRedo) {
            Button("Undo") { workspace.undo() }.keyboardShortcut("z")
            Button("Redo") { workspace.redo() }.keyboardShortcut("z", modifiers: [.command, .shift])
        }
        CommandGroup(replacing: .appTermination) {
            Button("Quit Tally") { workspace.quit() }
                .keyboardShortcut("q")
        }
    }
}

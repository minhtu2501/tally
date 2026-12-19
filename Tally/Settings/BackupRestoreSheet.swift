import AppKit
import Observation
import SwiftUI
import UniformTypeIdentifiers

/// Holds state for browsing backup snapshots, validating a selection, and restoring copies.
@MainActor
@Observable
final class BackupRestoreModel {
    enum FolderState: Equatable {
        case idle
        case loading
        case loaded([BackupSnapshotEntry])
        case noFolder
        case unavailable(String)
    }

    enum SelectionState: Equatable {
        case none
        case inspecting(URL)
        case ready(LoadedBackupSnapshot)
        case invalid(URL, String)
    }

    let backups: NoteBackupController
    private(set) var folderState: FolderState = .idle
    private(set) var selection: SelectionState = .none
    private(set) var restoreError: String?
    private(set) var isRestoring = false

    @ObservationIgnored private var inspectTask: Task<Void, Never>?

    init(backups: NoteBackupController) {
        self.backups = backups
    }

    var selectedURL: URL? {
        switch selection {
        case .none: nil
        case .inspecting(let url), .invalid(let url, _): url
        case .ready(let snapshot): snapshot.url
        }
    }

    var validatedSnapshot: LoadedBackupSnapshot? {
        if case .ready(let snapshot) = selection { return snapshot }
        return nil
    }

    func loadFolderSnapshots() async {
        guard backups.hasFolder else {
            folderState = .noFolder
            return
        }
        folderState = .loading
        do {
            let entries = try await backups.listSnapshots()
            folderState = .loaded(entries)
            if selection == .none, let newest = entries.first {
                selectSnapshot(at: newest.url)
            }
        } catch {
            folderState = .unavailable(error.localizedDescription)
        }
    }

    func selectSnapshot(at url: URL) {
        restoreError = nil
        inspectTask?.cancel()
        selection = .inspecting(url)
        inspectTask = Task { [weak self] in
            guard let self else { return }
            do {
                let loaded = try await backups.inspectSnapshot(at: url)
                guard !Task.isCancelled else { return }
                selection = .ready(loaded)
            } catch {
                guard !Task.isCancelled else { return }
                selection = .invalid(url, error.localizedDescription)
            }
        }
    }

    @discardableResult
    func restoreSelected() -> [TallyNote]? {
        guard let snapshot = validatedSnapshot, !isRestoring else { return nil }
        isRestoring = true
        restoreError = nil
        defer { isRestoring = false }
        do {
            return try backups.restoreSnapshot(snapshot)
        } catch {
            restoreError = error.localizedDescription
            return nil
        }
    }

    func cancelPendingInspection() {
        inspectTask?.cancel()
        inspectTask = nil
    }
}

struct BackupRestoreSheet: View {
    let workspace: TallyWorkspace
    var onRestored: (([TallyNote]) -> Void)? = nil

    @Environment(\.dismiss) private var dismiss
    @State private var model: BackupRestoreModel

    init(workspace: TallyWorkspace, onRestored: (([TallyNote]) -> Void)? = nil) {
        self.workspace = workspace
        self.onRestored = onRestored
        _model = State(initialValue: BackupRestoreModel(backups: workspace.backups))
    }

    private var theme: ColorTheme { workspace.preferences.colorTheme }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Restore Notepads")
                    .font(.headline)
                Text("Restored notepads are added as new copies and never overwrite your current notepads.")
                    .font(.caption)
                    .foregroundStyle(.dimmed)
                    .fixedSize(horizontal: false, vertical: true)
            }

            snapshotListArea

            if model.selection != .none {
                selectionPreview
            }

            if let error = model.restoreError {
                Label(error, systemImage: "exclamationmark.triangle")
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Divider()

            HStack {
                Button("Choose File or Folder…") {
                    chooseSnapshotFromPanel()
                }
                Spacer()
                Button("Cancel") {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)
                Button("Restore Copies") {
                    if let restored = model.restoreSelected() {
                        onRestored?(restored)
                        dismiss()
                    }
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(model.validatedSnapshot == nil || model.isRestoring)
            }
        }
        .padding(18)
        .frame(width: 470)
        .themed(theme)
        .themedBackground(theme)
        .task {
            await model.loadFolderSnapshots()
        }
        .onDisappear {
            model.cancelPendingInspection()
        }
    }

    @ViewBuilder
    private var snapshotListArea: some View {
        switch model.folderState {
        case .idle, .loading:
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Loading snapshots…")
                    .foregroundStyle(.dimmed)
            }
            .frame(maxWidth: .infinity, minHeight: 96)
            .background(panelBackground)

        case .noFolder:
            VStack(spacing: 6) {
                Text("No backup folder is selected.")
                    .font(.subheadline)
                Text("Choose a Tally backup file, a legacy note file, or a legacy Notes folder below.")
                    .font(.caption)
                    .foregroundStyle(.dimmed)
                    .multilineTextAlignment(.center)
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 96)
            .background(panelBackground)

        case .unavailable(let message):
            VStack(spacing: 8) {
                Label(message, systemImage: "exclamationmark.triangle")
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .multilineTextAlignment(.center)
                HStack(spacing: 8) {
                    Button("Retry") {
                        Task { await model.loadFolderSnapshots() }
                    }
                    .controlSize(.small)
                    Text("or choose a snapshot file below.")
                        .font(.caption)
                        .foregroundStyle(.dimmed)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 96)
            .background(panelBackground)

        case .loaded(let entries):
            if entries.isEmpty {
                VStack(spacing: 6) {
                    Text("No completed snapshots found in this folder yet.")
                        .font(.subheadline)
                    Text("Run Backup Now in Settings, or choose another backup file or legacy Notes folder.")
                        .font(.caption)
                        .foregroundStyle(.dimmed)
                        .multilineTextAlignment(.center)
                }
                .padding(14)
                .frame(maxWidth: .infinity, minHeight: 96)
                .background(panelBackground)
            } else {
                ScrollView {
                    VStack(spacing: 2) {
                        ForEach(entries) { entry in
                            snapshotRow(entry)
                        }
                    }
                    .padding(6)
                    .background(ThinScrollersAttachment())
                }
                .frame(height: min(CGFloat(entries.count) * 32 + 12, 172))
                .background(panelBackground)
            }
        }
    }

    private func snapshotRow(_ entry: BackupSnapshotEntry) -> some View {
        let isSelected = model.selectedURL?.resolvingSymlinksInPath().standardizedFileURL
            == entry.url.resolvingSymlinksInPath().standardizedFileURL
        let noun = entry.noteCount == 1 ? "notepad" : "notepads"

        return Button {
            model.selectSnapshot(at: entry.url)
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "checkmark")
                    .font(.system(size: 11, weight: .semibold))
                    .opacity(isSelected ? 1 : 0)
                    .frame(width: 14)
                Text(entry.createdAt.formatted(date: .abbreviated, time: .shortened))
                    .lineLimit(1)
                Spacer(minLength: 8)
                Text("\(entry.noteCount) \(noun)")
                    .font(.caption)
                    .foregroundStyle(isSelected ? AnyShapeStyle(.white.opacity(0.85)) : AnyShapeStyle(.dimmed))
            }
            .foregroundStyle(isSelected ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
            .padding(.horizontal, 8)
            .frame(height: 30)
            .background {
                RoundedRectangle(cornerRadius: 6)
                    .fill(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.clear))
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    @ViewBuilder
    private var selectionPreview: some View {
        VStack(alignment: .leading, spacing: 6) {
            switch model.selection {
            case .none:
                EmptyView()
            case .inspecting(let url):
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Validating \(url.lastPathComponent)…")
                        .font(.caption)
                        .foregroundStyle(.dimmed)
                }
            case .invalid(let url, let message):
                Label("\(url.lastPathComponent): \(message)", systemImage: "exclamationmark.triangle")
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            case .ready(let snapshot):
                let noun = snapshot.notes.count == 1 ? "notepad" : "notepads"
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.circle")
                        .foregroundStyle(.dimmed)
                    Text("\(snapshot.notes.count) \(noun) ready to restore as new copies")
                        .font(.subheadline.weight(.medium))
                    if let sourceLabel = sourceKindLabel(snapshot.sourceKind) {
                        Spacer()
                        Text(sourceLabel)
                            .font(.caption)
                            .foregroundStyle(.dimmed)
                    }
                }
                Text(noteTitlesSummary(snapshot.notes))
                    .font(.caption)
                    .foregroundStyle(.dimmed)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(panelBackground)
    }

    private var panelBackground: some View {
        RoundedRectangle(cornerRadius: 8)
            .fill(Color(nsColor: theme.palette.editorBackground))
            .overlay {
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(.quaternary, lineWidth: 1)
            }
    }

    private func sourceKindLabel(_ kind: LoadedBackupSnapshot.SourceKind) -> String? {
        switch kind {
        case .snapshot: nil
        case .legacyNoteFile: "Legacy note file"
        case .legacyNotesFolder: "Legacy Notes folder"
        }
    }

    private func noteTitlesSummary(_ notes: [NoteBackupRecord]) -> String {
        let previewLimit = 5
        let shown = notes.prefix(previewLimit).map(\.title).joined(separator: ", ")
        if notes.count > previewLimit {
            return "\(shown), +\(notes.count - previewLimit) more"
        }
        return shown
    }

    private func chooseSnapshotFromPanel() {
        let panel = NSOpenPanel()
        panel.title = "Choose Backup Snapshot"
        panel.prompt = "Select"
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.json, .folder]
        if let folder = try? workspace.backups.resolveFolder() {
            panel.directoryURL = folder
        }
        if panel.runModal() == .OK, let url = panel.url {
            model.selectSnapshot(at: url)
        }
    }
}

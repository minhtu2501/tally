import AppKit
import SwiftUI

struct TallyWindow: View {
    let workspace: TallyWorkspace

    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings
    @State private var renameTarget: TallyNote?
    @State private var editedTitle = ""
    @State private var isRenaming = false
    @State private var showRates = false
    @State private var visited: Set<UUID> = []

    private var library: NoteLibrary { workspace.library }

    var body: some View {
        // The notes list lives in a toolbar dropdown, so the editor spans the whole window.
        detail
        .frame(minWidth: 520, minHeight: 370)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                NotesMenuButton(library: library, rename: beginRename, delete: workspace.requestDelete)
            }
            ToolbarItem(placement: .primaryAction) {
                SettingsLink {
                    Label("Settings", systemImage: "gearshape")
                }
                .help("Open Settings")
            }
        }
        .background(WindowAttachment(attach: workspace.trackWindow).allowsHitTesting(false))
        .onAppear {
            let openWindow = openWindow
            let openSettings = openSettings
            workspace.start(
                openWorkspace: { TallyScenes.openWorkspace(with: openWindow) },
                openSettings: { openSettings() }
            )
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            workspace.becameActive()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.willCloseNotification)) { notification in
            if let window = notification.object as? NSWindow { workspace.closedWindow(window) }
        }
        .onChange(of: library.selectedID, initial: true) {
            if let id = library.selectedID { visited.insert(id) }
        }
        .alert(
            workspace.deletion.prompt?.title ?? "Delete Notepad?",
            isPresented: Binding(get: { workspace.deletion.isPresented }, set: { workspace.deletion.isPresented = $0 }),
            presenting: workspace.deletion.prompt
        ) { prompt in
            Button(prompt.confirmLabel, role: .destructive) { workspace.confirmDelete(prompt) }
            Button("Cancel", role: .cancel) { workspace.deletion.cancel() }
        } message: { prompt in
            Text(prompt.message)
        }
        .alert("Rename Notepad", isPresented: $isRenaming) {
            TextField("Name", text: $editedTitle)
            Button("Cancel", role: .cancel) { renameTarget = nil }
            Button("Rename") {
                if let renameTarget { library.rename(renameTarget, to: editedTitle) }
                renameTarget = nil
            }
        }
    }

    private var detail: some View {
        VStack(spacing: 0) {
            if let note = library.selected {
                noteDetail(note)
            } else {
                ContentUnavailableView {
                    Label("No Notepad Open", systemImage: "note.text")
                } actions: {
                    Button("New Notepad") { library.create() }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            storageStatus
            footer
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private func noteDetail(_ note: TallyNote) -> some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(note.title)
                    .font(.system(size: 28, weight: .semibold, design: .serif))
                    .lineLimit(1)
                    .accessibilityAddTraits(.isHeader)
                Button { beginRename(note) } label: {
                    Image(systemName: "pencil")
                        .foregroundStyle(.secondary)
                        .padding(5)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Rename Notepad")
                .help("Rename Notepad")
                Spacer()
            }
            .padding(.horizontal, 3)

            VStack(spacing: 0) {
                HStack {
                    Text("Calculations").frame(maxWidth: .infinity, alignment: .leading)
                    Spacer(minLength: 0)
                    Text("Results").frame(width: 100, alignment: .trailing)
                }
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(Color(nsColor: .controlBackgroundColor))
                Divider()
                if let services = workspace.services {
                    ZStack {
                        // Keep each visited editor's caret and scroll position.
                        ForEach(library.notes.filter { $0.id == note.id || visited.contains($0.id) }) { document in
                            let selected = document.id == note.id
                            NoteEditor(
                                host: workspace.editorHost(for: document, services: services, surface: .workspace),
                                content: workspace.makeEditor(for: document, services: services),
                                text: document.text, isSelected: selected
                            )
                            .opacity(selected ? 1 : 0)
                            .allowsHitTesting(selected)
                            .accessibilityHidden(!selected)
                            .zIndex(selected ? 1 : 0)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ProgressView()
                        .controlSize(.small)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .accessibilityLabel("Preparing the editor")
                }
            }
            .clipShape(.rect(cornerRadius: 9))
            .overlay {
                RoundedRectangle(cornerRadius: 9).strokeBorder(.quaternary, lineWidth: 1)
                    .allowsHitTesting(false)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 14)
        .padding(.bottom, 10)
    }

    @ViewBuilder
    private var storageStatus: some View {
        if let error = library.saveError {
            HStack {
                Label("Couldn’t save changes", systemImage: "exclamationmark.triangle.fill")
                    .help(error)
                Spacer()
                Button("Retry Save") { library.retrySaves() }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 8)
        }
        if library.unreadableCount > 0 || library.folderError != nil {
            HStack {
                Label(
                    library.folderError == nil ? "Some notepads couldn’t be opened" : "Couldn’t read the Notepads folder",
                    systemImage: "exclamationmark.triangle"
                )
                .help(library.folderError ?? "Original files are still in the Notepads folder.")
                Spacer()
                Button("Show Folder") { NSWorkspace.shared.activateFileViewerSelecting([library.folder]) }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 8)
        }
    }

    private var footer: some View {
        HStack(spacing: 6) {
            if library.selected != nil, !library.hasUnsavedNotes {
                Label("Saved on this Mac", systemImage: "checkmark.circle")
            }
            Spacer()
            Button {
                showRates.toggle()
            } label: {
                Label(workspace.rateSummary?.datedTitle ?? "Loading currency rates", systemImage: rateSymbol)
            }
            .buttonStyle(.plain)
            .help("Currency rate status")
            .popover(isPresented: $showRates, arrowEdge: .bottom) {
                rateDetails
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 22)
        .padding(.bottom, 10)
    }

    private var rateSymbol: String {
        if workspace.isRefreshing { return "arrow.clockwise" }
        switch workspace.rateSummary?.kind {
        case .stale, .fallback, .unavailable: return "clock.badge.exclamationmark"
        default: return "arrow.left.arrow.right"
        }
    }

    private var rateDetails: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(workspace.rateSummary?.datedTitle ?? "Currency Rates")
                .font(.headline)
            if workspace.isRefreshing {
                Text("Checking for updated rates…").foregroundStyle(.secondary)
            } else if let error = workspace.rateError {
                Text("Refresh failed. \(error)").foregroundStyle(.secondary)
            }
            Text("Pairs missing from the downloaded table may use bundled fallback rates.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button("Refresh Rates") { workspace.refreshRates() }
                .disabled(workspace.isRefreshing)
        }
        .padding(16)
        .frame(width: 300, alignment: .leading)
    }

    private func beginRename(_ note: TallyNote) {
        renameTarget = note
        editedTitle = note.title
        isRenaming = true
    }
}

private struct WindowAttachment: NSViewRepresentable {
    let attach: (NSWindow) -> Void

    func makeNSView(context: Context) -> Probe { Probe(attach: attach) }
    func updateNSView(_ view: Probe, context: Context) {}

    final class Probe: NSView {
        private let attach: (NSWindow) -> Void

        init(attach: @escaping (NSWindow) -> Void) {
            self.attach = attach
            super.init(frame: .zero)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("Use init(attach:)") }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let window { attach(window) }
        }
    }
}

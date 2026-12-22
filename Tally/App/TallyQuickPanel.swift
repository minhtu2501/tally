import AppKit
import SwiftUI

@MainActor
final class TallyQuickPanelController: NSObject {
    private weak var workspace: TallyWorkspace?
    private var item: NSStatusItem?
    private var panel: QuickPanel?
    private var localMonitor: Any?
    private var outsideMonitor: Any?

    init(workspace: TallyWorkspace) {
        self.workspace = workspace
    }

    func install() {
        guard item == nil else { return }
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        self.item = item
        guard let button = item.button else { return }
        button.image = NSImage(systemSymbolName: "equal.circle", accessibilityDescription: "Tally")
        button.image?.isTemplate = true
        button.toolTip = "Tally"
        button.target = self
        button.action = #selector(toggle)
    }

    @objc private func toggle() {
        if panel?.isVisible == true {
            dismiss()
        } else {
            show()
        }
    }

    private func show() {
        guard let workspace, let button = item?.button, let window = button.window,
              let screen = window.screen else { return }
        let anchor = window.convertToScreen(button.convert(button.bounds, to: nil))
        let panel = panel ?? makePanel(workspace: workspace)
        self.panel = panel
        let usable = screen.visibleFrame.insetBy(dx: 8, dy: 0)
        let width = min(552, usable.width)
        let height = min(360, usable.height)
        let left = min(max(anchor.midX - width / 2, usable.minX), usable.maxX - width)
        let top = min(anchor.minY - 4, usable.maxY)
        panel.setFrame(NSRect(x: left, y: top - height, width: width, height: height), display: true)
        panel.makeKeyAndOrderFront(nil)
        workspace.becameActive()
        workspace.focusEditor(on: .quick)
        monitorDismissal(panel: panel, statusWindow: window, anchor: anchor)
    }

    var isVisible: Bool { panel?.isVisible == true }

    /// A click in `window` stays inside the quick notepad: the panel itself, or a popover it shows.
    static func isPart(of panel: NSWindow, _ window: NSWindow?) -> Bool {
        var window = window
        while let current = window {
            if current === panel { return true }
            window = current.parent
        }
        return false
    }

    func dismiss() {
        if workspace?.marketStatusSurface == .quick { workspace?.marketStatusSurface = nil }
        if let localMonitor { NSEvent.removeMonitor(localMonitor) }
        if let outsideMonitor { NSEvent.removeMonitor(outsideMonitor) }
        localMonitor = nil
        outsideMonitor = nil
        panel?.orderOut(nil)
        workspace?.refreshImageLineSelection()
    }

    private func monitorDismissal(panel: NSPanel, statusWindow: NSWindow, anchor: NSRect) {
        let mouse: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: [mouse, .keyDown]) { [weak self, weak panel, weak statusWindow] event in
            guard let self, let panel else { return event }
            if event.type == .keyDown {
                if event.window === panel, event.keyCode == 53 {
                    // Escape closes the Rates and Prices popover first, and the panel only after it.
                    if workspace?.marketStatusSurface == .quick {
                        workspace?.marketStatusSurface = nil
                    } else {
                        dismiss()
                    }
                    return nil
                }
            } else if !Self.isPart(of: panel, event.window) && event.window !== statusWindow {
                dismiss()
            }
            return event
        }
        outsideMonitor = NSEvent.addGlobalMonitorForEvents(matching: mouse) { [weak self] _ in
            // The status item owns its click, including when another app is active.
            if !anchor.contains(NSEvent.mouseLocation) { self?.dismiss() }
        }
    }

    private func makePanel(workspace: TallyWorkspace) -> QuickPanel {
        let panel = QuickPanel(
            contentRect: NSRect(x: 0, y: 0, width: 552, height: 360),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false
        )
        panel.title = "Tally Quick Notepad"
        panel.isReleasedWhenClosed = false
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.level = .popUpMenu
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .transient]
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.workspace = workspace
        let host = NSHostingView(rootView: QuickNotepadView(workspace: workspace))
        host.sizingOptions = []
        panel.contentView = host
        return panel
    }
}

final class QuickPanel: NSPanel {
    weak var workspace: TallyWorkspace?

    override var canBecomeKey: Bool { true }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let key = event.charactersIgnoringModifiers?.lowercased()
        if let workspace, !workspace.isRecordingShortcut {
            if flags == [.command, .shift], key == "f" {
                workspace.showSearch()
                return true
            }
            if flags == [.command, .shift], key == "c" {
                workspace.copyCurrentNote(format: .plainText)
                return true
            }
            if flags == [.command, .shift, .option], key == "c" {
                workspace.copyCurrentNote(format: .markdown)
                return true
            }
            if flags == [.command, .shift], key == "e" {
                workspace.exportCurrentNote(format: .plainText)
                return true
            }
            if flags == [.command, .shift, .option], key == "e" {
                workspace.exportCurrentNote(format: .markdown)
                return true
            }
        }
        guard flags == .command || flags == [.command, .shift],
              let editor = firstResponder as? NSTextView else {
            return super.performKeyEquivalent(with: event)
        }
        switch (key, flags.contains(.shift)) {
        case ("z", false): workspace?.undo()
        case ("z", true): workspace?.redo()
        case ("a", false): editor.selectAll(nil)
        case ("c", false): editor.copy(nil)
        case ("x", false): editor.cut(nil)
        case ("v", false): editor.paste(nil)
        default: return super.performKeyEquivalent(with: event)
        }
        return true
    }
}

struct QuickNotepadView: View {
    let workspace: TallyWorkspace

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "equal.circle.fill")
                    .font(.system(size: 19))
                    .foregroundStyle(.tint)
                    .accessibilityHidden(true)
                Menu {
                    QuickNotesMenuItems(workspace: workspace)
                } label: {
                    Text(workspace.library.selected?.title ?? "Notepads")
                        .font(.system(.headline, design: .serif))
                        .lineLimit(1)
                }
                .menuStyle(.borderlessButton)
                .themedMenuLabel(workspace.preferences.colorTheme)
                .frame(maxWidth: 275, alignment: .leading)
                .fixedSize()
                .accessibilityLabel("Choose Notepad")
                Spacer()
                Button { workspace.showWindow() } label: {
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Open Full Window")
                .help("Open Full Window")
                Menu {
                    QuickMoreActionsItems(workspace: workspace)
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .menuStyle(.borderlessButton)
                .themedMenuLabel(workspace.preferences.colorTheme)
                .menuIndicator(.hidden)
                .fixedSize()
                .accessibilityLabel("More Actions")
            }
            .padding(.horizontal, 14)
            .frame(height: 47)
            Divider()
            if let note = workspace.library.selected, let services = workspace.services {
                NoteEditor(
                    host: workspace.editorHost(for: note, services: services, surface: .quick),
                    content: workspace.makeEditor(for: note, services: services, surface: .quick),
                    text: note.text, isSelected: true,
                    onSelect: { host in workspace.applyPendingReveal(for: note.id, on: host, surface: .quick) }
                )
                .id(note.id)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if workspace.library.selected != nil {
                ProgressView().controlSize(.small)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                Button("New Notepad") { workspace.library.create() }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            Divider()
            TallyFooter(workspace: workspace, surface: .quick, spacing: 8) {
                if let error = workspace.library.saveError {
                    Button("Retry Save", systemImage: "exclamationmark.triangle") { workspace.library.retrySaves() }
                        .help(error)
                } else if let status = workspace.exportStatus {
                    Label(status.message, systemImage: status.symbol)
                } else if workspace.library.selected != nil {
                    Label("Saved on this Mac", systemImage: "checkmark.circle")
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .frame(minHeight: 34)
        }
        .onChange(of: workspace.library.selectedID) { workspace.checkMarketPrices() }
        .themed(workspace.preferences.colorTheme)
        .background(Color(nsColor: workspace.preferences.colorTheme.palette.windowBackground))
        .clipShape(.rect(cornerRadius: 13))
        .overlay {
            RoundedRectangle(cornerRadius: 13).strokeBorder(.quaternary)
                .allowsHitTesting(false)
        }
    }
}

/// The quick notepad's notes menu: the notes, New Notepad and New from Template.
struct QuickNotesMenuItems: View {
    let workspace: TallyWorkspace

    var body: some View {
        ForEach(workspace.library.recentNotes) { note in
            Button {
                workspace.library.select(note.id)
            } label: {
                if note.id == workspace.library.selectedID {
                    Label(note.title, systemImage: "checkmark")
                } else {
                    Text(note.title)
                }
            }
        }
        Divider()
        Button("New Notepad") { workspace.library.create() }
        NoteTemplateMenu(place: .quickNotesMenu, workspace: workspace)
    }
}

/// The quick notepad's More Actions (…) menu.
struct QuickMoreActionsItems: View {
    let workspace: TallyWorkspace

    var body: some View {
        Button("Search All Notepads…") { workspace.showSearch() }
        Menu("Copy or Export") {
            NoteExportMenuItems(workspace: workspace)
        }
        .disabled(!workspace.canExportCurrentNote)
        Button("Insert Default Currency") { workspace.insertCurrency() }
        NoteTemplateMenu(place: .quickMoreActions, workspace: workspace)
        Divider()
        if let available = workspace.updates.toolbarAvailableRelease {
            let title = workspace.updates.isPendingRelaunch
                ? "Update Installed (\(available.version.string))…"
                : "Update Available (\(available.version.string))…"
            Button(title) {
                workspace.showUpdates()
            }
        }
        Button("Check for Updates…") { workspace.checkForUpdatesManually() }
        Button("Settings…") { workspace.showSettings() }
        Divider()
        Button("Quit Tally") { workspace.quit() }
    }
}

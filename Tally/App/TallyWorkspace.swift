import AppKit
import Observation
import SwiftUI
import TallyEngine

@MainActor
@Observable
final class TallyWorkspace {
    enum Surface: CaseIterable { case workspace, quick }

    let library: NoteLibrary
    let deletion: NoteDeletionFlow
    let preferences: TallyPreferences
    private let currencyRates: CurrencyRateService

    private(set) var services: TallyEditor.Services?
    private(set) var rateSummary: RateSummary?
    private(set) var rateError: String?
    private(set) var isRefreshing = false
    private(set) var shortcutError: String?
    private(set) var activeShortcut: GlobalShortcut?

    @ObservationIgnored private var editors: [Surface: [UUID: TallyEditorHost]] = [:]
    @ObservationIgnored private var snapshot: ExchangeRateSnapshot?
    @ObservationIgnored private var refreshAttempt: Date?
    @ObservationIgnored private var refreshTask: Task<Void, Never>?
    @ObservationIgnored private var openWorkspace: (() -> Void)?
    @ObservationIgnored private var openSettings: (() -> Void)?
    @ObservationIgnored private weak var window: NSWindow?
    @ObservationIgnored private lazy var quickPanel = TallyQuickPanelController(workspace: self)
    @ObservationIgnored var isRecordingShortcut = false
    @ObservationIgnored private var localeObserver: (any NSObjectProtocol)?
    @ObservationIgnored private var launchObserver: (any NSObjectProtocol)?
    @ObservationIgnored private lazy var hotKey = GlobalHotKey { [weak self] in
        if let self, !self.isRecordingShortcut { self.toggleWindow() }
    }

    init(root: URL, defaults: UserDefaults) {
        library = NoteLibrary(root: root, defaults: defaults)
        deletion = NoteDeletionFlow(library: library)
        preferences = TallyPreferences(defaults: defaults)
        currencyRates = CurrencyRateService(cacheURL: root.appending(path: "exchange-rates.json"))
        // NSApp doesn't exist yet when SwiftUI creates the workspace. Apply the stored appearance
        // before the first window appears so a launch never flashes the wrong one.
        launchObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.willFinishLaunchingNotification, object: nil, queue: nil
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.applyAppearance() }
        }
    }

    /// Windows, panels, popovers and alerts all inherit the application's appearance.
    func applyAppearance() {
        NSApp.appearance = preferences.appearance.nsAppearance
    }

    func start(openWorkspace: @escaping () -> Void, openSettings: @escaping () -> Void) {
        self.openWorkspace = openWorkspace
        self.openSettings = openSettings
        quickPanel.install()
        if localeObserver == nil {
            // Number input follows the macOS Region, so rebuild the parser when it changes.
            localeObserver = NotificationCenter.default.addObserver(
                forName: NSLocale.currentLocaleDidChangeNotification, object: nil, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.updateResultFormat() }
            }
        }
        if activeShortcut == nil, let stored = preferences.hotKey {
            setShortcut(stored)
        }
        becameActive()
    }

    func becameActive() {
        library.retrySaves()
        if let snapshot { rateSummary = RateSummary(snapshot: snapshot) }
        if refreshAttempt.map({ Date.now.timeIntervalSince($0) > 12 * 3600 }) ?? true {
            refreshRates()
        }
    }

    func refreshRates() {
        guard refreshTask == nil else { return }
        isRefreshing = true
        rateError = nil
        refreshAttempt = .now
        refreshTask = Task { [weak self, currencyRates] in
            // Restore cached or bundled quotes before starting any network request.
            if self?.snapshot == nil {
                let cached = await currencyRates.snapshot()
                self?.use(cached)
            }
            do {
                try await currencyRates.refresh()
                let refreshed = await currencyRates.snapshot()
                self?.use(refreshed)
            } catch {
                self?.rateError = error.localizedDescription
            }
            self?.isRefreshing = false
            self?.refreshTask = nil
        }
    }

    func updateResultFormat() {
        if let snapshot {
            services = TallyServices.make(
                snapshot: snapshot, precision: preferences.precision, numberLocale: preferences.numberStyle.locale
            )
        }
    }

    private func use(_ snapshot: ExchangeRateSnapshot) {
        self.snapshot = snapshot
        rateSummary = RateSummary(snapshot: snapshot)
        updateResultFormat()
    }

    func trackWindow(_ window: NSWindow) {
        self.window = window
    }

    func closedWindow(_ window: NSWindow) {
        if self.window === window { self.window = nil }
    }

    func toggleWindow() {
        if let window, window.isVisible && !window.isMiniaturized {
            window.orderOut(nil)
        } else {
            showWindow()
        }
    }

    func showWindow() {
        quickPanel.dismiss()
        NSApp.activate()
        if let window {
            if window.isMiniaturized { window.deminiaturize(nil) }
            window.makeKeyAndOrderFront(nil)
        } else {
            openWorkspace?()
        }
    }

    func showSettings() {
        quickPanel.dismiss()
        NSApp.activate()
        openSettings?()
    }

    /// Asks to delete a note; the full window shows the confirmation.
    func requestDelete(_ id: UUID) {
        if window?.isVisible != true || window?.isMiniaturized == true { showWindow() }
        deletion.request(id)
    }

    func confirmDelete(_ prompt: NoteDeletionFlow.Prompt) {
        if deletion.confirm(prompt) {
            for surface in Surface.allCases { editors[surface]?[prompt.noteID] = nil }
        } else if let error = library.deleteError {
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = "Couldn’t delete “\(prompt.title)”"
            alert.informativeText = error
            alert.runModal()
        }
    }

    /// ⌘1–⌘9: open the nth note in the dropdown's order.
    func selectNote(digit: Int) {
        guard let id = NoteShortcuts.target(digit: digit, in: library, isRecordingShortcut: isRecordingShortcut) else { return }
        library.select(id)
        // The quick panel switches in place; otherwise bring up the full window.
        if !quickPanel.isVisible { showWindow() }
    }

    func setShortcut(_ shortcut: GlobalShortcut?) {
        do {
            try hotKey.set(shortcut)
            activeShortcut = shortcut
            preferences.hotKey = shortcut
            shortcutError = nil
        } catch {
            shortcutError = error.localizedDescription
        }
    }

    func makeEditor(for note: TallyNote, services: TallyEditor.Services, surface: Surface) -> TallyEditor {
        let document = Binding(get: { note.text }, set: { [weak self] in self?.edit(note, text: $0) })
        let width = surface == .quick ? preferences.quickResultsWidth : preferences.resultsWidth
        return TallyEditor(
            document: document, services: services, font: preferences.font, theme: preferences.colorTheme,
            resultsWidth: width.map { CGFloat($0) },
            onResultsResize: { [weak self] in self?.resizeResults(on: surface, to: $0, finished: $1) }
        )
    }

    private func resizeResults(on surface: Surface, to width: CGFloat?, finished: Bool) {
        // The dragged editor resizes itself; the others pick up the stored width when the drag ends.
        guard finished else { return }
        switch surface {
        case .workspace: preferences.resultsWidth = width.map { Double($0) }
        case .quick: preferences.quickResultsWidth = width.map { Double($0) }
        }
    }

    func editorHost(for note: TallyNote, services: TallyEditor.Services, surface: Surface) -> TallyEditorHost {
        if let host = editors[surface]?[note.id] { return host }
        let host = TallyEditorHost(rootView: makeEditor(for: note, services: services, surface: surface))
        host.useUndoManager(note.undoManager)
        editors[surface, default: [:]][note.id] = host
        return host
    }

    private func edit(_ note: TallyNote, text: String) {
        let previous = note.text
        guard !previous.utf16.elementsEqual(text.utf16) else { return }

        // Both surfaces edit the same source. Register changes on the note so undo
        // never replays a TextKit range against a different view's newer text.
        let undo = note.undoManager
        let needsGroup = undo.groupingLevel == 0
        if needsGroup { undo.beginUndoGrouping() }
        undo.registerUndo(withTarget: note) { [weak self] note in
            MainActor.assumeIsolated { self?.edit(note, text: previous) }
        }
        undo.setActionName("Typing")
        if needsGroup { undo.endUndoGrouping() }
        library.edit(note, text: text)
        for surface in Surface.allCases {
            editors[surface]?[note.id]?.synchronize(text)
        }
    }

    func focusEditor(on surface: Surface) {
        guard let note = library.selected, let host = editors[surface]?[note.id] else { return }
        host.synchronize(note.text)
        host.focusEditor()
    }

    private var activeEditor: TallyEditorHost? {
        guard let id = library.selectedID else { return nil }
        return Surface.allCases.compactMap { editors[$0]?[id] }.first { host in
            guard let window = host.window else { return false }
            return window.isVisible && window.attachedSheet == nil && window === NSApp.keyWindow
        }
    }

    func insertCurrency() {
        activeEditor?.insertCurrency(preferences.currency)
    }

    func undo() {
        (activeEditor?.undoManager ?? NSApp.keyWindow?.firstResponder?.undoManager)?.undo()
    }

    func redo() {
        (activeEditor?.undoManager ?? NSApp.keyWindow?.firstResponder?.undoManager)?.redo()
    }

    func quit() {
        library.retrySaves()
        guard !library.hasUnsavedNotes else {
            showWindow()
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = "Some notes couldn’t be saved"
            alert.informativeText = library.saveError ?? "Try saving again before quitting Tally."
            alert.addButton(withTitle: "Keep Tally Open")
            alert.runModal()
            return
        }
        NSApp.terminate(nil)
    }
}

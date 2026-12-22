import AppKit
import Observation
import SwiftUI
import TallyEngine

@MainActor
@Observable
final class TallyWorkspace {
    enum Surface: CaseIterable { case workspace, quick }

    struct EditorRevealRequest: Equatable {
        let noteID: UUID
        let range: NSRange
        let showIndicator: Bool
        /// The editor that should take it, so the window doesn't take the quick panel's cursor.
        var surface: Surface = .workspace
    }

    enum SearchOpenOutcome: Equatable {
        case opened(noteID: UUID, range: NSRange)
        case stale(NoteSearchValidation)
    }

    let library: NoteLibrary
    let deletion: NoteDeletionFlow
    let rename: NoteRenameFlow
    let preferences: TallyPreferences
    let backups: NoteBackupController
    let updates: AppUpdateController
    private let currencyRates: CurrencyRateService
    private let coinPrices: CoinPriceService
    private let stockPrices: StockPriceService
    private let goldPrices: GoldPriceService
    private let showsMenuBarItem: Bool
    private let exportIO: NoteExportIO

    private(set) var services: TallyEditor.Services?
    private(set) var rateSummary: RateSummary?
    private(set) var rateError: String?
    private(set) var isRefreshing = false
    /// Nil while the open note uses no coin.
    private(set) var coinStatus: CoinPriceStatus?
    private(set) var coinError: String?
    /// Nil while the open note uses no ticker.
    private(set) var stockStatus: StockPriceStatus?
    private(set) var stockError: String?
    /// Nil while the open note uses no gold.
    private(set) var goldStatus: GoldPriceStatus?
    private(set) var goldError: String?
    private(set) var shortcutError: String?
    private(set) var activeShortcut: GlobalShortcut?
    var isRestorePresented = false
    var isSearchPresented = false
    var requestedSettingsTab: TallySettings.Tab?
    private(set) var pendingReveal: EditorRevealRequest?
    private(set) var exportStatus: NoteExportStatus?
    private(set) var hasImageLineSelection = false
    /// The sum of the selected lines in each note's editor on each surface.
    private(set) var selectionTotals: [Surface: [UUID: SelectionTotal]] = [:]

    @ObservationIgnored private var editors: [Surface: [UUID: TallyEditorHost]] = [:]
    @ObservationIgnored private var lastSelectionSurface: Surface?
    @ObservationIgnored private var snapshot: ExchangeRateSnapshot?
    @ObservationIgnored private var coinPriceTable: [String: CoinPrice] = [:]
    @ObservationIgnored private var stockSnapshot = StockSnapshot()
    @ObservationIgnored private var goldSnapshot = GoldSnapshot()
    @ObservationIgnored private var used = MarketSymbols()
    @ObservationIgnored private var priceCheck: Task<Void, Never>?
    @ObservationIgnored private var coinExpiry: Task<Void, Never>?
    @ObservationIgnored private var refreshTask: Task<Void, Never>?
    @ObservationIgnored private var rateChecks: Task<Void, Never>?
    @ObservationIgnored private var wakeObserver: (any NSObjectProtocol)?
    @ObservationIgnored private var openWorkspace: (() -> Void)?
    @ObservationIgnored private var openSettings: (() -> Void)?
    @ObservationIgnored private weak var window: NSWindow?
    @ObservationIgnored private var searchRequestID = 0
    @ObservationIgnored private var pendingOpenSearchID: Int?
    @ObservationIgnored private var deminiaturizeObserver: (any NSObjectProtocol)?
    @ObservationIgnored private lazy var quickPanel = TallyQuickPanelController(workspace: self)
    @ObservationIgnored var isRecordingShortcut = false
    @ObservationIgnored private var localeObserver: (any NSObjectProtocol)?
    @ObservationIgnored private var launchObserver: (any NSObjectProtocol)?
    @ObservationIgnored private var exportStatusDismissal: Task<Void, Never>?
    @ObservationIgnored private lazy var hotKey = GlobalHotKey { [weak self] in
        if let self, !self.isRecordingShortcut { self.toggleWindow() }
    }

    /// `showsMenuBarItem` is false when the windows are only drawn offscreen, for the README.
    init(
        root: URL,
        defaults: UserDefaults,
        currencyRates: CurrencyRateService? = nil,
        backupStore: NoteBackupStore = NoteBackupStore(),
        showsMenuBarItem: Bool = true,
        exportIO: NoteExportIO = .live,
        makeUpdateController: ((TallyPreferences, @escaping @MainActor () -> Bool) -> AppUpdateController)? = nil
    ) {
        self.showsMenuBarItem = showsMenuBarItem
        self.exportIO = exportIO
        let library = NoteLibrary(root: root, defaults: defaults)
        self.library = library
        deletion = NoteDeletionFlow(library: library)
        rename = NoteRenameFlow(library: library)
        let preferences = TallyPreferences(defaults: defaults)
        self.preferences = preferences
        backups = NoteBackupController(library: library, preferences: preferences, store: backupStore)
        let prepareForRelaunch: @MainActor () -> Bool = { [weak library] in
            guard let library else { return true }
            library.retrySaves()
            return !library.hasUnsavedNotes
        }
        updates = makeUpdateController?(preferences, prepareForRelaunch) ?? AppUpdateController(
            preferences: preferences,
            prepareForRelaunch: prepareForRelaunch
        )
        self.currencyRates = currencyRates ?? CurrencyRateService(cacheURL: root.appending(path: "exchange-rates.json"))
        coinPrices = CoinPriceService(scheduleURL: root.appending(path: "coin-requests.json"))
        stockPrices = StockPriceService(cacheURL: root.appending(path: "stock-prices.json"))
        goldPrices = GoldPriceService(cacheURL: root.appending(path: "gold-prices.json"))
        // Apply the stored appearance before the first window appears so a launch never shows the wrong one.
        // Up to macOS 26 SwiftUI creates the workspace before NSApp exists, so wait for launching to begin.
        // macOS 27 creates it once the app is already running, after willFinishLaunching, so apply it now.
        if NSApp != nil {
            applyAppearance()
        } else {
            launchObserver = NotificationCenter.default.addObserver(
                forName: NSApplication.willFinishLaunchingNotification, object: nil, queue: nil
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.applyAppearance() }
            }
        }
    }

    /// Windows, panels, popovers and alerts all inherit the application's appearance.
    func applyAppearance() {
        NSApp.appearance = preferences.appearance.nsAppearance
    }

    func start(openWorkspace: @escaping () -> Void, openSettings: @escaping () -> Void) {
        self.openWorkspace = openWorkspace
        self.openSettings = openSettings
        if showsMenuBarItem { quickPanel.install() }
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
        if rateChecks == nil { keepRatesCurrent() }
        if !backups.isScheduling { backups.keepBackupsCurrent() }
        if !updates.isScheduling { updates.keepUpdatesCurrent() }
        becameActive()
    }

    func becameActive() {
        library.retrySaves()
        if snapshot == nil {
            refreshRates()
        } else {
            Task { await checkRates() }
        }
        Task { await backups.runAutomaticBackupIfDue() }
        if updates.isScheduling {
            Task { await updates.checkAutomaticallyIfDue() }
        }
        checkMarketPrices()
    }

    /// Looks for coins, tickers and gold in the open note once typing pauses, so a half-typed ticker is not
    /// looked up, then asks for fresh prices if it has any. The price services decide whether a
    /// request is due, so this is safe to call on every edit.
    func checkMarketPrices() {
        refreshImageLineSelection()
        priceCheck?.cancel()
        priceCheck = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled, let self else { return }
            let text = library.selected?.text ?? ""
            let parser = TallyParser(locale: preferences.numberStyle.locale ?? .current)
            let symbols = await Task.detached(priority: .utility) { parser.marketSymbols(in: text) }.value
            guard !Task.isCancelled else { return }
            used = symbols
            updateCoinStatus()
            updateStockStatus()
            updateGoldStatus()
            refreshCoinPrices()
            refreshStockPrices()
            refreshGoldPrices()
        }
    }

    /// Runs apart from `priceCheck`, so typing never cancels a request that is already on its way.
    private func refreshCoinPrices() {
        let coins = used.coins
        let isActive = isNoteOnScreen
        Task { [weak self, coinPrices] in
            do {
                try await coinPrices.refresh(for: coins, isActive: isActive)
                self?.coinError = nil
            } catch {
                self?.coinError = error.localizedDescription
            }
            await self?.showCoinPrices()
        }
    }

    /// Shows the current coin prices and comes back when the first of them expires, even if the app is
    /// left untouched until then.
    private func showCoinPrices() async {
        use(await coinPrices.prices())
        let expiry = await coinPrices.nextExpiry()
        coinExpiry?.cancel()
        coinExpiry = expiry.map { expiry in
            Task { [weak self] in
                // This clock keeps running while the Mac sleeps.
                try? await Task.sleep(for: .seconds(max(1, expiry.timeIntervalSinceNow)))
                if !Task.isCancelled { await self?.showCoinPrices() }
            }
        }
    }

    private func refreshStockPrices() {
        let tickers = used.tickers
        let isActive = isNoteOnScreen
        Task { [weak self, stockPrices] in
            do {
                try await stockPrices.refresh(for: tickers, isActive: isActive)
                self?.stockError = nil
            } catch {
                self?.stockError = error.localizedDescription
            }
            self?.use(await stockPrices.snapshot())
        }
    }

    private func refreshGoldPrices() {
        let types = used.gold
        let isActive = isNoteOnScreen
        let rates = snapshot
        Task { [weak self, goldPrices] in
            do {
                try await goldPrices.refresh(for: types, isActive: isActive, rates: rates)
                self?.goldError = nil
            } catch {
                self?.goldError = error.localizedDescription
            }
            self?.use(await goldPrices.snapshot())
        }
    }

    /// The quick notepad takes typing without activating the app, so it counts as active by itself.
    private var isNoteOnScreen: Bool {
        quickPanel.isVisible || (NSApp.isActive && window?.isVisible == true)
    }

    private func use(_ prices: [String: CoinPrice]) {
        guard prices != coinPriceTable else { return }
        coinPriceTable = prices
        updateResultFormat()
        updateCoinStatus()
    }

    private func use(_ stocks: StockSnapshot) {
        guard stocks != stockSnapshot else { return }
        stockSnapshot = stocks
        updateResultFormat()
        updateStockStatus()
    }

    private func use(_ gold: GoldSnapshot) {
        guard gold != goldSnapshot else { return }
        goldSnapshot = gold
        updateResultFormat()
        updateGoldStatus()
    }

    private func updateGoldStatus() {
        let status = used.gold.isEmpty ? nil : goldSnapshot.status(for: used.gold)
        if status != goldStatus { goldStatus = status }
    }

    private func updateStockStatus() {
        let status = used.tickers.isEmpty ? nil : stockSnapshot.status(for: used.tickers)
        if status != stockStatus { stockStatus = status }
    }

    private func updateCoinStatus() {
        let status = used.coins.isEmpty ? nil : snapshot?.with(coinPrices: coinPriceTable).coinStatus(for: used.coins)
        if status != coinStatus { coinStatus = status }
    }

    /// Tally can stay in the menu bar for days without being activated, so the rates are also checked
    /// every hour and after the Mac wakes, once the network has had a moment to come back.
    func keepRatesCurrent(
        every interval: Duration = .seconds(60 * 60), afterWake delay: Duration = .seconds(10),
        notifications: NotificationCenter = NSWorkspace.shared.notificationCenter
    ) {
        rateChecks = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: interval)
                guard let self else { return }
                await checkRates()
            }
        }
        wakeObserver = notifications.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                try? await Task.sleep(for: delay)
                await self?.checkRates()
            }
        }
    }

    /// Refreshes the rates if the table may be out of date; the service decides.
    func checkRates() async {
        // The table can turn stale just by being left alone.
        if let snapshot { rateSummary = RateSummary(snapshot: snapshot) }
        guard await currencyRates.needsRefresh() else { return }
        refreshRates()
        await refreshTask?.value
    }

    func refreshRates() {
        guard refreshTask == nil else { return }
        isRefreshing = true
        rateError = nil
        refreshTask = Task { [weak self, currencyRates, stockPrices, goldPrices] in
            // Restore cached or bundled quotes before starting any network request.
            if self?.snapshot == nil {
                let cached = await currencyRates.snapshot()
                self?.stockSnapshot = await stockPrices.snapshot()
                self?.goldSnapshot = await goldPrices.snapshot()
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
                snapshot: snapshot.with(coinPrices: coinPriceTable), stocks: stockSnapshot, gold: goldSnapshot,
                precision: preferences.precision, numberLocale: preferences.numberStyle.locale
            )
        }
    }

    private func use(_ snapshot: ExchangeRateSnapshot) {
        self.snapshot = snapshot
        rateSummary = RateSummary(snapshot: snapshot)
        updateResultFormat()
        updateCoinStatus()
    }

    func trackWindow(_ window: NSWindow) {
        self.window = window
        if let requestID = pendingOpenSearchID, requestID == searchRequestID {
            pendingOpenSearchID = nil
            presentSearchWhenReady(on: window, requestID: requestID)
        }
    }

    func closedWindow(_ window: NSWindow) {
        if self.window === window {
            self.window = nil
            cancelPendingSearch()
            isSearchPresented = false
        }
    }

    func toggleWindow() {
        if let window, window.isVisible && !window.isMiniaturized {
            cancelPendingSearch()
            isSearchPresented = false
            window.orderOut(nil)
        } else {
            showWindow()
        }
    }

    func showWindow() {
        cancelPendingSearch()
        openOrFrontWindow()
    }

    private func openOrFrontWindow() {
        quickPanel.dismiss()
        NSApp?.activate()
        if let window {
            if window.isMiniaturized { window.deminiaturize(nil) }
            if !window.isMiniaturized { window.makeKeyAndOrderFront(nil) }
        } else {
            openWorkspace?()
        }
    }

    func showSettings() {
        cancelPendingSearch()
        isSearchPresented = false
        quickPanel.dismiss()
        NSApp?.activate()
        openSettings?()
    }

    func showUpdates() {
        requestedSettingsTab = .updates
        showSettings()
    }

    func checkForUpdatesManually() {
        showUpdates()
        Task { await updates.checkManually() }
    }

    func showRestore() {
        cancelPendingSearch()
        isSearchPresented = false
        showWindow()
        isRestorePresented = true
    }

    func showSearch() {
        guard !isRecordingShortcut else { return }
        cancelPendingSearch()
        let requestID = searchRequestID

        if let window {
            let wasReady = window.isVisible && !window.isMiniaturized
            let wasQuickVisible = quickPanel.isVisible
            if !wasReady || wasQuickVisible { isSearchPresented = false }
            openOrFrontWindow()
            if wasReady && !wasQuickVisible {
                isSearchPresented = true
            } else {
                presentSearchWhenReady(on: window, requestID: requestID)
            }
        } else {
            isSearchPresented = false
            guard openWorkspace != nil else { return }
            pendingOpenSearchID = requestID
            openOrFrontWindow()
        }
    }

    private func cancelPendingSearch() {
        searchRequestID += 1
        pendingOpenSearchID = nil
        removeDeminiaturizeObserver()
    }

    private func removeDeminiaturizeObserver() {
        if let deminiaturizeObserver {
            NotificationCenter.default.removeObserver(deminiaturizeObserver)
            self.deminiaturizeObserver = nil
        }
    }

    private func presentSearchWhenReady(on targetWindow: NSWindow, requestID: Int) {
        if targetWindow.isMiniaturized {
            removeDeminiaturizeObserver()
            deminiaturizeObserver = NotificationCenter.default.addObserver(
                forName: NSWindow.didDeminiaturizeNotification,
                object: targetWindow,
                queue: .main
            ) { [weak self, weak targetWindow] _ in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.removeDeminiaturizeObserver()
                    guard self.searchRequestID == requestID,
                          let targetWindow,
                          self.window === targetWindow else {
                        return
                    }
                    targetWindow.makeKeyAndOrderFront(nil)
                    self.presentSearchOnMainTurn(for: targetWindow, requestID: requestID)
                }
            }
            return
        }
        presentSearchOnMainTurn(for: targetWindow, requestID: requestID)
    }

    private func presentSearchOnMainTurn(for targetWindow: NSWindow, requestID: Int) {
        DispatchQueue.main.async { [weak self, weak targetWindow] in
            guard let self,
                  self.searchRequestID == requestID,
                  !self.isRecordingShortcut,
                  !self.isRestorePresented,
                  !self.deletion.isPresented,
                  !self.rename.isPresented,
                  let targetWindow,
                  self.window === targetWindow,
                  targetWindow.isVisible,
                  !targetWindow.isMiniaturized else {
                return
            }
            self.isSearchPresented = true
        }
    }

    @discardableResult
    func openSearchHit(_ hit: NoteSearchHit) -> SearchOpenOutcome {
        let validation = NoteSearchEngine.revalidate(hit, in: library)
        guard case .valid(let noteID, let range, let highlight) = validation else {
            return .stale(validation)
        }
        cancelPendingSearch()
        library.select(noteID)
        isSearchPresented = false
        for host in editors[.workspace]?.values ?? [:].values {
            host.clearPendingReveal()
        }
        pendingReveal = EditorRevealRequest(noteID: noteID, range: range, showIndicator: highlight)
        openOrFrontWindow()
        if let host = editors[.workspace]?[noteID], host.window != nil {
            applyPendingReveal(for: noteID, on: host)
        }
        return .opened(noteID: noteID, range: range)
    }

    func applyPendingReveal(for noteID: UUID, on host: TallyEditorHost, surface: Surface = .workspace) {
        guard let request = pendingReveal else { return }
        guard library.selectedID == request.noteID else {
            pendingReveal = nil
            return
        }
        guard request.noteID == noteID, request.surface == surface else { return }
        pendingReveal = nil
        if let note = library.notes.first(where: { $0.id == noteID }) {
            host.synchronize(note.text)
        }
        host.reveal(range: request.range, showIndicator: request.showIndicator)
    }

    /// Makes a note from a template, selects it, and puts the cursor at the end of its first
    /// amount in the editor on `surface`. The app menu passes `nil`: it opens the full window.
    @discardableResult
    func createNote(from template: NoteTemplate, on surface: Surface?) -> TallyNote {
        let note = library.create(title: template.title, text: template.text)
        let cursor = NSRange(location: template.cursorOffset, length: 0)
        pendingReveal = EditorRevealRequest(noteID: note.id, range: cursor, showIndicator: false, surface: surface ?? .workspace)
        // The new note's editor takes the request when it first appears.
        if surface == nil { showWindow() }
        return note
    }

    /// Asks to delete a note; the full window shows the confirmation.
    func requestDelete(_ id: UUID) {
        cancelPendingSearch()
        isSearchPresented = false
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
        cancelPendingSearch()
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
            onResultsResize: { [weak self] in self?.resizeResults(on: surface, to: $0, finished: $1) },
            onSelectionChange: { [weak self] range in
                self?.handleEditorSelectionChange(for: note.id, on: surface, range: range)
            },
            onSelectionTotalChange: { [weak self] total in
                guard let self, self.selectionTotals[surface]?[note.id] != total else { return }
                self.selectionTotals[surface, default: [:]][note.id] = total
            }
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
        checkMarketPrices()
        for surface in Surface.allCases {
            editors[surface]?[note.id]?.synchronize(text)
        }
    }

    func focusEditor(on surface: Surface) {
        guard let note = library.selected, let host = editors[surface]?[note.id] else { return }
        host.synchronize(note.text)
        host.focusEditor()
        lastSelectionSurface = surface
        refreshImageLineSelection()
    }

    private func handleEditorSelectionChange(for noteID: UUID, on surface: Surface, range: NSRange) {
        guard library.selectedID == noteID else { return }
        lastSelectionSurface = surface
        guard let note = library.selected else {
            if hasImageLineSelection { hasImageLineSelection = false }
            return
        }
        let hasSelection = NoteImageSelection.selectedLineRange(in: note.text, selection: range) != nil
        if hasImageLineSelection != hasSelection {
            hasImageLineSelection = hasSelection
        }
    }

    func refreshImageLineSelection() {
        guard let note = library.selected,
              let range = activeImageEditorHost()?.editor?.selectedRange() else {
            if hasImageLineSelection { hasImageLineSelection = false }
            return
        }
        let hasSelection = NoteImageSelection.selectedLineRange(in: note.text, selection: range) != nil
        if hasImageLineSelection != hasSelection {
            hasImageLineSelection = hasSelection
        }
    }

    private var activeEditor: TallyEditorHost? {
        guard let id = library.selectedID else { return nil }
        return Surface.allCases.compactMap { editors[$0]?[id] }.first { host in
            guard let window = host.window else { return false }
            return window.isVisible && window.attachedSheet == nil && window === NSApp.keyWindow
        }
    }

    private func activeImageEditorHost() -> TallyEditorHost? {
        guard let id = library.selectedID else { return nil }
        if let active = activeEditor {
            return active
        }
        if quickPanel.isVisible, let host = editors[.quick]?[id] {
            return host
        }
        if window?.isVisible == true, let host = editors[.workspace]?[id] {
            return host
        }
        if let focused = Surface.allCases.compactMap({ editors[$0]?[id] }).first(where: { host in
            guard let editor = host.editor else { return false }
            return host.window?.firstResponder === editor
        }) {
            return focused
        }
        if let surface = lastSelectionSurface, let host = editors[surface]?[id] {
            return host
        }
        return nil
    }

    private func resolvedImageAppearance() -> NSAppearance {
        if let injected = exportIO.appearance() {
            return injected
        }
        if let explicit = preferences.appearance.nsAppearance {
            return explicit
        }
        if let hostAppearance = activeImageEditorHost()?.window?.effectiveAppearance {
            return hostAppearance
        }
        if let windowAppearance = window?.effectiveAppearance {
            return windowAppearance
        }
        if let appAppearance = NSApp?.effectiveAppearance {
            return appAppearance
        }
        return NSAppearance(named: .aqua)!
    }

    func insertCurrency() {
        activeEditor?.insertCurrency(preferences.currency)
    }

    var canExportCurrentNote: Bool {
        library.selected != nil && services != nil
    }

    var copyImageActionTitle: String {
        hasImageLineSelection ? "Copy Selection as Image" : "Copy as Image"
    }

    var exportPNGActionTitle: String {
        hasImageLineSelection ? "Export Selection as PNG…" : "Export as PNG…"
    }

    func copyCurrentNoteAsImage() {
        Task { await performCopyCurrentNoteAsImage() }
    }

    @discardableResult
    func performCopyCurrentNoteAsImage(
        configuration: NoteImageRenderer.Configuration? = nil
    ) async -> Result<EncodedNoteImage, NoteExportError> {
        let captured: CapturedImageExport
        switch captureImageExport(configuration: configuration) {
        case .failure(let error):
            exportIO.presentError("Couldn’t copy image", error.localizedDescription)
            return .failure(error)
        case .success(let value):
            captured = value
        }

        let rendered: RenderedNoteImage
        switch await evaluateAndRenderImage(captured) {
        case .failure(let error):
            exportIO.presentError("Couldn’t copy image", error.localizedDescription)
            return .failure(error)
        case .success(let image):
            rendered = image
        }

        let encoded: EncodedNoteImage
        let encodingResult: Result<EncodedNoteImage, NoteExportError> = await Task.detached(priority: .userInitiated) {
            do {
                return .success(try NoteImageRenderer.encodeForPasteboard(rendered))
            } catch let error as NoteExportError {
                return .failure(error)
            } catch {
                return .failure(.imageEncodingFailed)
            }
        }.value
        switch encodingResult {
        case .failure(let error):
            exportIO.presentError("Couldn’t copy image", error.localizedDescription)
            return .failure(error)
        case .success(let value):
            encoded = value
        }

        let pasteboard = exportIO.pasteboard()
        guard NoteImageRenderer.writeToPasteboard(pasteboard, encoded: encoded) else {
            let error = NoteExportError.clipboardUnavailable
            exportIO.presentError("Couldn’t copy image", error.localizedDescription)
            return .failure(error)
        }

        let message = (rendered.document.isSelection ? "Copied selection as image" : "Copied image")
            + (rendered.document.transfers?.statusSuffix ?? "")
        showExportStatus(NoteExportStatus(message: message, symbol: "doc.on.clipboard"))
        return .success(encoded)
    }

    func exportCurrentNoteAsPNG() {
        Task { await performExportCurrentNoteAsPNG() }
    }

    @discardableResult
    func performExportCurrentNoteAsPNG(
        configuration: NoteImageRenderer.Configuration? = nil
    ) async -> Result<URL?, NoteExportError> {
        // Capture one immutable snapshot immediately before any async work or NSSavePanel presentation.
        let captured: CapturedImageExport
        switch captureImageExport(configuration: configuration) {
        case .failure(let error):
            exportIO.presentError("Couldn’t export notepad", error.localizedDescription)
            return .failure(error)
        case .success(let value):
            captured = value
        }

        let rendered: RenderedNoteImage
        switch await evaluateAndRenderImage(captured) {
        case .failure(let error):
            exportIO.presentError("Couldn’t export “\(captured.snapshot.title)”", error.localizedDescription)
            return .failure(error)
        case .success(let image):
            rendered = image
        }

        let pngResult: Result<Data, NoteExportError> = await Task.detached(priority: .userInitiated) {
            do {
                return .success(try NoteImageRenderer.encodePNG(rendered))
            } catch let error as NoteExportError {
                return .failure(error)
            } catch {
                return .failure(.imageEncodingFailed)
            }
        }.value
        let pngData: Data
        switch pngResult {
        case .failure(let error):
            exportIO.presentError("Couldn’t export “\(captured.snapshot.title)”", error.localizedDescription)
            return .failure(error)
        case .success(let data):
            pngData = data
        }

        cancelPendingSearch()
        isSearchPresented = false
        if quickPanel.isVisible {
            quickPanel.dismiss()
            NSApp?.activate()
        }

        guard let destination = exportIO.choosePNGDestination(captured.snapshot.title) else {
            return .success(nil)
        }

        do {
            try exportIO.writeData(pngData, destination)
        } catch {
            let exportError = NoteExportError.writeFailed(error.localizedDescription)
            exportIO.presentError("Couldn’t export “\(captured.snapshot.title)”", exportError.localizedDescription)
            return .failure(exportError)
        }

        let message = "Exported \(destination.lastPathComponent)" + (rendered.document.transfers?.statusSuffix ?? "")
        showExportStatus(NoteExportStatus(message: message, symbol: "checkmark.circle"))
        return .success(destination)
    }

    private struct CapturedImageExport {
        let snapshot: NoteExportSnapshot
        let selection: NSRange?
        let services: TallyEditor.Services
        let font: NSFont
        let theme: ColorTheme
        let appearance: NSAppearance
        let configuration: NoteImageRenderer.Configuration
        let transferAccount: TransferAccount?
    }

    private func captureImageExport(
        configuration: NoteImageRenderer.Configuration?
    ) -> Result<CapturedImageExport, NoteExportError> {
        guard let note = library.selected else {
            return .failure(.noSelectedNote)
        }
        guard let services else {
            return .failure(.resultsPending)
        }
        let snapshot = NoteExportSnapshot(
            noteID: note.id,
            title: note.title,
            text: note.text,
            locale: exportIO.locale()
        )
        let selection = activeImageEditorHost()?.editor?.selectedRange()
        return .success(CapturedImageExport(
            snapshot: snapshot,
            selection: selection,
            services: services,
            font: preferences.font,
            theme: preferences.colorTheme,
            appearance: resolvedImageAppearance(),
            configuration: configuration ?? exportIO.imageConfiguration,
            transferAccount: preferences.addsTransferCodes ? preferences.transferAccount : nil
        ))
    }

    private func evaluateAndRenderImage(
        _ captured: CapturedImageExport
    ) async -> Result<RenderedNoteImage, NoteExportError> {
        let snapshot = captured.snapshot
        let selection = captured.selection
        let services = captured.services
        let transferAccount = captured.transferAccount
        let documentResult: Result<NoteImageDocument, NoteExportError> = await Task.detached(priority: .userInitiated) {
            do {
                let doc = try NoteImageExporter.prepare(
                    snapshot: snapshot, selection: selection, services: services, transferAccount: transferAccount
                )
                return .success(doc)
            } catch let error as NoteExportError {
                return .failure(error)
            } catch {
                return .failure(.evaluationFailed(error.localizedDescription))
            }
        }.value

        let document: NoteImageDocument
        switch documentResult {
        case .failure(let error):
            return .failure(error)
        case .success(let value):
            document = value
        }

        do {
            let rendered = try NoteImageRenderer.render(
                document,
                font: captured.font,
                theme: captured.theme,
                appearance: captured.appearance,
                configuration: captured.configuration
            )
            return .success(rendered)
        } catch let error as NoteExportError {
            return .failure(error)
        } catch {
            return .failure(.imageEncodingFailed)
        }
    }

    @discardableResult
    func copyCurrentNote(format: NoteExportFormat) -> Result<String, NoteExportError> {
        switch renderedCurrentNoteSnapshot(format: format) {
        case .failure(let error):
            exportIO.presentError("Couldn’t copy notepad", error.localizedDescription)
            return .failure(error)
        case .success(let payload):
            let pasteboard = exportIO.pasteboard()
            pasteboard.clearContents()
            guard pasteboard.setString(payload.rendered, forType: .string) else {
                let error = NoteExportError.clipboardUnavailable
                exportIO.presentError("Couldn’t copy notepad", error.localizedDescription)
                return .failure(error)
            }
            showExportStatus(NoteExportStatus(message: format.copiedStatusMessage, symbol: "doc.on.clipboard"))
            return .success(payload.rendered)
        }
    }

    @discardableResult
    func exportCurrentNote(format: NoteExportFormat) -> Result<URL?, NoteExportError> {
        // Capture and render one consistent snapshot before opening NSSavePanel so background
        // rate updates or edits cannot produce torn output.
        let payload: (snapshot: NoteExportSnapshot, rendered: String)
        switch renderedCurrentNoteSnapshot(format: format) {
        case .failure(let error):
            exportIO.presentError("Couldn’t export notepad", error.localizedDescription)
            return .failure(error)
        case .success(let prepared):
            payload = prepared
        }

        let data = Data(payload.rendered.utf8)
        cancelPendingSearch()
        isSearchPresented = false
        if quickPanel.isVisible {
            quickPanel.dismiss()
            NSApp?.activate()
        }

        guard let destination = exportIO.chooseDestination(payload.snapshot.title, format) else {
            return .success(nil)
        }

        do {
            try exportIO.writeData(data, destination)
        } catch {
            let exportError = NoteExportError.writeFailed(error.localizedDescription)
            exportIO.presentError("Couldn’t export “\(payload.snapshot.title)”", exportError.localizedDescription)
            return .failure(exportError)
        }

        showExportStatus(NoteExportStatus(message: "Exported \(destination.lastPathComponent)", symbol: "checkmark.circle"))
        return .success(destination)
    }

    private func renderedCurrentNoteSnapshot(
        format: NoteExportFormat
    ) -> Result<(snapshot: NoteExportSnapshot, rendered: String), NoteExportError> {
        guard let note = library.selected else {
            return .failure(.noSelectedNote)
        }
        guard let services else {
            return .failure(.resultsPending)
        }
        let snapshot = NoteExportSnapshot(
            noteID: note.id,
            title: note.title,
            text: note.text,
            locale: exportIO.locale()
        )
        do {
            let rendered = try NoteExporter.export(snapshot: snapshot, services: services, format: format)
            return .success((snapshot, rendered))
        } catch let error as NoteExportError {
            return .failure(error)
        } catch {
            return .failure(.evaluationFailed(error.localizedDescription))
        }
    }

    /// The sum of the lines selected in the open note on `surface`, when there is one to show.
    func selectionTotal(on surface: Surface) -> SelectionTotal? {
        library.selectedID.flatMap { selectionTotals[surface]?[$0] }
    }

    /// Copies the sum or average of the selected lines as the results column copies a result. It reads the
    /// readout as it is now: when `note` isn't open, or its editor on `surface` has no amounts right now,
    /// as while an edit waits for its results, nothing is copied.
    func copySelectionTotal(named name: String, on surface: Surface, of note: UUID) {
        guard library.selectedID == note,
              let value = selectionTotals[surface]?[note]?.copies.first(where: { $0.name == name })?.value
        else { return }
        let pasteboard = exportIO.pasteboard()
        pasteboard.clearContents()
        pasteboard.setString(value, forType: .string)
        showExportStatus(NoteExportStatus(message: "Copied \(name) \(value)", symbol: "doc.on.clipboard"))
    }

    private func showExportStatus(_ status: NoteExportStatus) {
        exportStatusDismissal?.cancel()
        exportStatus = status
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested, userInfo: [
            .announcement: status.message,
            .priority: NSAccessibilityPriorityLevel.high.rawValue,
        ])
        exportStatusDismissal = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.5))
            guard !Task.isCancelled else { return }
            self?.exportStatus = nil
        }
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

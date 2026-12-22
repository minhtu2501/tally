import AppKit
import SwiftUI

struct TallyWindow: View {
    let workspace: TallyWorkspace

    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings
    @State private var showRates = false
    @State private var visited: Set<UUID> = []

    private var library: NoteLibrary { workspace.library }
    private var theme: ColorTheme { workspace.preferences.colorTheme }

    var body: some View {
        // The notes list lives in a toolbar dropdown, so the editor spans the whole window.
        detail
        .themed(theme)
        // Themed windows let their own background show through the title bar.
        .toolbarBackground(theme == .standard ? .automatic : .hidden, for: .windowToolbar)
        .frame(minWidth: 520, minHeight: 370)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                NotesMenuButton(workspace: workspace, theme: theme, rename: workspace.rename.begin, delete: workspace.requestDelete)
            }
            ToolbarItem(placement: .primaryAction) {
                NoteSearchButton(workspace: workspace, theme: theme)
            }
            ToolbarItem(placement: .primaryAction) {
                NoteExportToolbarButton(workspace: workspace)
            }
            if workspace.updates.showsToolbarIndicator {
                ToolbarItem(placement: .primaryAction) {
                    UpdateToolbarButton(workspace: workspace, theme: theme)
                }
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
            workspace.checkMarketPrices()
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
        .sheet(
            item: Binding(
                get: { workspace.rename.session },
                set: { if $0 == nil { workspace.rename.cancel() } }
            )
        ) { session in
            NoteRenameSheet(flow: workspace.rename, theme: theme)
                .id(session.id)
        }
        .sheet(isPresented: Binding(get: { workspace.isRestorePresented }, set: { workspace.isRestorePresented = $0 })) {
            BackupRestoreSheet(workspace: workspace)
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
        .background(Color(nsColor: theme.palette.windowBackground))
    }

    private func noteDetail(_ note: TallyNote) -> some View {
        VStack(spacing: 0) {
            if let services = workspace.services {
                ZStack {
                    // Keep each visited editor's caret and scroll position.
                    ForEach(library.notes.filter { $0.id == note.id || visited.contains($0.id) }) { document in
                        let selected = document.id == note.id
                        NoteEditor(
                            host: workspace.editorHost(for: document, services: services, surface: .workspace),
                            content: workspace.makeEditor(for: document, services: services, surface: .workspace),
                            text: document.text, isSelected: selected,
                            onSelect: selected ? { host in
                                workspace.applyPendingReveal(for: document.id, on: host)
                            } : nil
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
        .padding(.horizontal, 20)
        .padding(.top, 8)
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
        VStack(alignment: .trailing, spacing: 4) {
            savedAndRates
            if let coins = workspace.coinStatus { CoinStatusLine(status: coins) }
            if let stocks = workspace.stockStatus { StockStatusLine(status: stocks) }
            if let gold = workspace.goldStatus { GoldStatusLine(status: gold) }
        }
        .font(.caption)
        .foregroundStyle(.dimmed)
        .padding(.horizontal, 22)
        .padding(.bottom, 10)
    }

    private var savedAndRates: some View {
        HStack(spacing: 6) {
            if let status = workspace.exportStatus {
                Label(status.message, systemImage: status.symbol)
                    .lineLimit(1)
            } else if library.selected != nil, !library.hasUnsavedNotes {
                Label("Saved on this Mac", systemImage: "checkmark.circle")
            }
            // Drawn over the space between the two, so nothing in the footer moves when it comes and goes.
            Spacer()
                .overlay { SelectionTotalReadout(workspace: workspace, surface: .workspace) }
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
                Text("Checking for updated rates…").foregroundStyle(.dimmed)
            } else if let error = workspace.rateError {
                Text("Refresh failed. \(error)").foregroundStyle(.dimmed)
            }
            Text("Pairs missing from the downloaded table may use bundled fallback rates.")
                .foregroundStyle(.dimmed)
                .fixedSize(horizontal: false, vertical: true)
            Divider()
            if let coins = workspace.coinStatus {
                Text(coins.title).font(.headline)
                if let error = workspace.coinError {
                    Text("Coin refresh failed. \(error)").foregroundStyle(.dimmed)
                }
                if !coins.missing.isEmpty { Text(coins.detail).foregroundStyle(.dimmed) }
            } else {
                Text("Coin prices load when the open note uses a coin, such as 0.5 BTC.")
                    .foregroundStyle(.dimmed)
                    .fixedSize(horizontal: false, vertical: true)
            }
            CoinGeckoCredit()
            Divider()
            if let stocks = workspace.stockStatus {
                Text(stocks.title).font(.headline)
                Text("From \(stocks.credit)").foregroundStyle(.dimmed)
                if let error = workspace.stockError {
                    Text("Stock refresh failed. \(error)").foregroundStyle(.dimmed)
                }
                if !stocks.missing.isEmpty { Text(stocks.detail).foregroundStyle(.dimmed) }
            }
            Text("Stocks on HNX and UPCoM come from VNDirect, and others from Yahoo Finance. Both are unofficial and may be delayed. Each ticker typed with $ in the open note is sent to the one that has it.")
                .foregroundStyle(.dimmed)
                .fixedSize(horizontal: false, vertical: true)
            if let gold = workspace.goldStatus {
                Divider()
                Text(gold.title).font(.headline)
                Text("From \(gold.credit)").foregroundStyle(.dimmed)
                if let error = workspace.goldError {
                    Text("Gold refresh failed. \(error)").foregroundStyle(.dimmed)
                }
                if !gold.missing.isEmpty { Text(gold.detail).foregroundStyle(.dimmed) }
                Text("Gold prices are PNJ's listed prices for SJC bars and 999.9 rings, from its public price board. It is unofficial and may be delayed.")
                    .foregroundStyle(.dimmed)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Link("Data sources and privacy", destination: URL(string: "https://github.com/minhtu2501/tally#data-sources-and-privacy")!)
            Button("Refresh Rates") {
                workspace.refreshRates()
                workspace.checkMarketPrices()
            }
                .disabled(workspace.isRefreshing)
        }
        .padding(16)
        .frame(width: 300, alignment: .leading)
        .themed(theme)
        .themedBackground(theme)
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

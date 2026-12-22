import AppKit
import Carbon
import SwiftUI
import TallyEngine

struct TallySettings: View {
    enum Tab: Hashable, CaseIterable, Identifiable {
        case general
        case editor
        case transfers
        case backups
        case updates

        var id: Self { self }

        var title: String {
            switch self {
            case .general: "General"
            case .editor: "Editor"
            case .transfers: "Transfers"
            case .backups: "Backups"
            case .updates: "Updates"
            }
        }
    }

    static let windowTitle = "Settings"
    private static let paneWidth: CGFloat = 480

    static func groupHeadings(for tab: Tab) -> [String?] {
        switch tab {
        case .general: [nil, "Shortcut"]
        case .editor: ["Editor", "Results"]
        case .transfers: ["Your Bank Account", "Note Images"]
        case .backups: ["Automatic Backups", "Snapshots & Recovery"]
        case .updates: ["Automatic Checks", "Software Update"]
        }
    }

    let workspace: TallyWorkspace
    @State private var selectedTab: Tab

    @State private var monitor: Any?
    @State private var recordingWindow: NSWindow?
    @State private var recordingHint: String?
    @State private var folderSelectionError: String?
    @State private var isShowingRestoreSheet = false

    @Environment(\.colorScheme) private var colorScheme

    init(workspace: TallyWorkspace, initialTab: Tab = .general) {
        self.workspace = workspace
        _selectedTab = State(initialValue: initialTab)
    }

    private var backups: NoteBackupController { workspace.backups }
    private var theme: ColorTheme { workspace.preferences.colorTheme }

    var body: some View {
        @Bindable var preferences = workspace.preferences

        VStack(spacing: 0) {
            sectionPicker
                .padding(.top, 8)
                .padding(.bottom, 12)

            Group {
                switch selectedTab {
                case .general:
                    generalPane(preferences: preferences)
                case .editor:
                    editorPane(preferences: preferences)
                case .transfers:
                    transfersPane(preferences: preferences)
                case .backups:
                    backupsPane
                case .updates:
                    updatesPane
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
        }
        .frame(width: Self.paneWidth)
        .fixedSize(horizontal: false, vertical: true)
        .navigationTitle(Self.windowTitle)
        .themed(theme)
        .themedBackground(theme)
        .toolbarBackground(theme == .standard ? .automatic : .hidden, for: .windowToolbar)
        .background(SettingsWindowChrome(title: Self.windowTitle, theme: theme).allowsHitTesting(false))
        .sheet(isPresented: $isShowingRestoreSheet) {
            BackupRestoreSheet(workspace: workspace) { _ in
                workspace.showWindow()
            }
        }
        .onChange(of: preferences.appearance) { workspace.applyAppearance() }
        .onChange(of: preferences.precision) { workspace.updateResultFormat() }
        .onChange(of: preferences.numberStyle) { workspace.updateResultFormat() }
        .onChange(of: selectedTab) { stopRecording() }
        .onChange(of: workspace.requestedSettingsTab, initial: true) {
            if let requested = workspace.requestedSettingsTab {
                selectedTab = requested
                workspace.requestedSettingsTab = nil
            }
        }
        .onDisappear { stopRecording() }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { notification in
            if let window = notification.object as? NSWindow, window === recordingWindow {
                stopRecording()
            }
        }
    }

    private var sectionPicker: some View {
        HStack {
            Spacer(minLength: 0)
            Picker("Settings Section", selection: $selectedTab) {
                ForEach(Tab.allCases) { tab in
                    Text(tab.title).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            // Keep the native segmented track and capsule instead of a colored bezel override.
            .tint(nil)
            .foregroundStyle(.primary)
            .accessibilityLabel("Settings Section")
            Spacer(minLength: 0)
        }
    }

    private func generalPane(preferences: TallyPreferences) -> some View {
        @Bindable var preferences = preferences
        let headings = Self.groupHeadings(for: .general)

        return VStack(alignment: .leading, spacing: 11) {
            settingsGroup(headings[0]) {
                settingsPickerRow("Appearance", selection: $preferences.appearance) {
                    ForEach(TallyPreferences.Appearance.allCases) { appearance in
                        Text(appearance.title).tag(appearance)
                    }
                }
                groupDivider
                settingsPickerRow("Color Theme", selection: $preferences.colorTheme) {
                    ForEach(ColorTheme.allCases) { colorTheme in
                        Label { Text(colorTheme.title) } icon: { Image(nsImage: colorTheme.swatch) }
                            .labelStyle(.titleAndIcon)
                            .tag(colorTheme)
                    }
                }
            }

            settingsGroup(headings[1]) {
                settingsRow("Show or Hide Full Window") {
                    HStack(spacing: 8) {
                        Text(workspace.activeShortcut?.label ?? "Off")
                            .monospaced()
                            .foregroundStyle(.dimmed)
                        Button(monitor == nil ? "Record…" : "Cancel") {
                            if monitor == nil { startRecording() } else { stopRecording() }
                        }
                        .fixedSize()
                        if preferences.hotKey != nil && monitor == nil {
                            Button("Clear") { workspace.setShortcut(nil) }
                                .fixedSize()
                        }
                    }
                }
                if let recordingHint {
                    groupDivider
                    Text(recordingHint)
                        .font(.caption)
                        .foregroundStyle(.dimmed)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                } else if let error = workspace.shortcutError {
                    groupDivider
                    Label(error, systemImage: "exclamationmark.triangle")
                        .font(.caption)
                        .foregroundStyle(errorForegroundStyle)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                }
            }
        }
    }

    private func editorPane(preferences: TallyPreferences) -> some View {
        @Bindable var preferences = preferences
        let headings = Self.groupHeadings(for: .editor)

        return VStack(alignment: .leading, spacing: 11) {
            settingsGroup(headings[0]) {
                settingsPickerRow("Font", selection: $preferences.fontFamily) {
                    ForEach(TallyPreferences.EditorFont.allCases) { font in
                        Text(font.title).tag(font)
                    }
                }
                groupDivider
                StepperRow(
                    title: "Font Size", value: $preferences.fontSize, range: TallyPreferences.fontSizes,
                    valueText: "\(preferences.fontSize) pt"
                )
            }

            settingsGroup(headings[1]) {
                settingsPickerRow("Number Format", selection: $preferences.numberStyle) {
                    ForEach(TallyPreferences.NumberStyle.allCases) { style in
                        Text(style.title).tag(style)
                    }
                }
                groupDivider
                StepperRow(
                    title: "Maximum Decimal Places", value: $preferences.precision, range: TallyPreferences.precisions,
                    valueText: "\(preferences.precision)"
                )
                groupDivider
                settingsPickerRow("Default Currency", selection: $preferences.currency) {
                    ForEach(TallyPreferences.currencies, id: \.self) { code in
                        Text(code).tag(code)
                    }
                }
                groupDivider
                Text("Edit → Insert Default Currency adds this code at the selection.")
                    .font(.caption)
                    .foregroundStyle(.dimmed)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
            }
        }
    }

    private func transfersPane(preferences: TallyPreferences) -> some View {
        @Bindable var preferences = preferences
        let headings = Self.groupHeadings(for: .transfers)
        let isComplete = preferences.transferAccount != nil

        return VStack(alignment: .leading, spacing: 11) {
            settingsGroup(headings[0]) {
                settingsPickerRow("Bank", selection: $preferences.transferBankBIN) {
                    Text("Choose…").tag(String?.none)
                    ForEach(VietnameseBank.all) { bank in
                        Text(bank.name).tag(String?.some(bank.bin))
                    }
                }
                groupDivider
                SettingsFieldRow(title: "Account Number", text: $preferences.transferAccountNumber, prompt: "Required",
                                 problem: TransferAccount.numberProblem(preferences.transferAccountNumber),
                                 errorColor: errorForegroundStyle, cleaned: TransferAccount.cleanedNumber)
                groupDivider
                SettingsFieldRow(title: "Account Holder", text: $preferences.transferHolderName, prompt: "Optional",
                                 errorColor: errorForegroundStyle)
                groupDivider
                SettingsFieldRow(title: "My Tag", text: $preferences.transferTag, prompt: "#an",
                                 problem: TransferAccount.tagProblem(preferences.transferTag),
                                 errorColor: errorForegroundStyle, cleaned: TransferAccount.cleanedTag)
                groupDivider
                settingsNote("My Tag is the tag that means you in lines such as chia đều #an #minh. These details stay on this Mac.")
            }

            settingsGroup(headings[1]) {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Add transfer QR codes to note images")
                            .accessibilityHidden(true)
                        Text("Copy as Image and Export as PNG add a code for each person who owes you. "
                             + "Anyone who gets the image can read your bank, account number, and name. "
                             + "Turning this off affects new images only."
                             + (isComplete ? "" : " Fill in the bank, account number, and tag first."))
                            .font(.caption)
                            .foregroundStyle(.dimmed)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 12)
                    Toggle("Add transfer QR codes to note images", isOn: $preferences.addsTransferCodes)
                        .toggleStyle(.switch)
                        .labelsHidden()
                        .controlSize(.small)
                        .disabled(!isComplete)
                        .accessibilityLabel("Add transfer QR codes to note images")
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
            }
        }
    }

    private var updatesPane: some View {
        let headings = Self.groupHeadings(for: .updates)
        let updates = workspace.updates

        return VStack(alignment: .leading, spacing: 11) {
            settingsGroup(headings[0]) {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Automatically check for updates")
                            .accessibilityHidden(true)
                        Text("Tally contacts GitHub to check for updates.")
                            .font(.caption)
                            .foregroundStyle(.dimmed)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 12)
                    Toggle("Automatically check for updates", isOn: autoUpdateToggleBinding)
                        .toggleStyle(.switch)
                        .labelsHidden()
                        .controlSize(.small)
                        .accessibilityLabel("Automatically check for updates")
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
            }

            settingsGroup(headings[1]) {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Version \(updates.currentVersion.string)")
                        if let lastCheck = updates.lastCheckDate {
                            Text("Last checked \(lastCheck.formatted(date: .abbreviated, time: .shortened))")
                                .font(.caption)
                                .foregroundStyle(.dimmed)
                        } else {
                            Text("Not checked yet")
                                .font(.caption)
                                .foregroundStyle(.dimmed)
                        }
                    }
                    Spacer(minLength: 12)
                    Button("Check Now") {
                        Task { await updates.checkManually() }
                    }
                    .fixedSize()
                    .disabled(updates.isBusy || updates.isPendingRelaunch)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)

                groupDivider

                UpdateSettingsStatusRow(updates: updates, errorColor: errorForegroundStyle)
            }
        }
    }

    private var backupsPane: some View {
        let headings = Self.groupHeadings(for: .backups)
        return VStack(alignment: .leading, spacing: 11) {
            settingsGroup(headings[0]) {
                HStack(alignment: .center, spacing: 12) {
                    Text("Back up daily while Tally is running")
                        .accessibilityHidden(true)
                    Spacer(minLength: 12)
                    Toggle("Back up daily while Tally is running", isOn: backupToggleBinding)
                        .toggleStyle(.switch)
                        .labelsHidden()
                        .controlSize(.small)
                        .accessibilityLabel("Back up daily while Tally is running")
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)

                groupDivider

                HStack(alignment: .center, spacing: 8) {
                    Text("Backup Folder")
                        .fixedSize(horizontal: true, vertical: false)
                    Spacer(minLength: 8)
                    Text(backups.folderName ?? "Not selected")
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .foregroundStyle(.dimmed)
                        .layoutPriority(-1)
                        .help(backups.folderPath ?? "Choose a folder such as iCloud Drive or Dropbox.")
                    Button(backups.hasFolder ? "Change…" : "Choose…") {
                        chooseBackupFolder(enableAfterPicking: false)
                    }
                    .fixedSize()
                    .disabled(backups.isBackingUp)
                    if backups.hasFolder {
                        Button("Clear") {
                            folderSelectionError = nil
                            backups.clearFolder()
                        }
                        .fixedSize()
                        .disabled(backups.isBackingUp)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)

                if let path = backups.folderPath {
                    groupDivider
                    HStack(alignment: .center, spacing: 8) {
                        Text(path)
                            .font(.caption)
                            .foregroundStyle(.dimmed)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .help(path)
                        Spacer(minLength: 8)
                        Button("Show in Finder") {
                            backups.revealFolderInFinder()
                        }
                        .controlSize(.small)
                        .fixedSize()
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                }
            }

            settingsGroup(headings[1]) {
                settingsRow("Actions") {
                    HStack(spacing: 8) {
                        Button("Backup Now") {
                            folderSelectionError = nil
                            Task { await backups.backupNow() }
                        }
                        .fixedSize()
                        .disabled(!backups.hasFolder || backups.isBackingUp)
                        Button("Restore…") {
                            isShowingRestoreSheet = true
                        }
                        .fixedSize()
                    }
                }
                groupDivider
                backupStatusView
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
            }
        }
    }

    private func settingsGroup<Content: View>(
        _ title: String? = nil,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            if let title {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .padding(.leading, 8)
                    .accessibilityAddTraits(.isHeader)
            }
            VStack(spacing: 0) {
                content()
            }
            .background(groupCardFill, in: RoundedRectangle(cornerRadius: 8))
            .overlay {
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(groupBorderColor, lineWidth: 1)
                    .allowsHitTesting(false)
            }
        }
    }

    private var errorForegroundStyle: Color {
        Color(nsColor: theme.palette.error)
    }

    private var groupCardFill: Color {
        if theme == .standard {
            return Color.primary.opacity(colorScheme == .dark ? 0.045 : 0.03)
        }
        return Color(nsColor: theme.palette.text).opacity(colorScheme == .dark ? 0.055 : 0.032)
    }

    private var groupBorderColor: Color {
        if theme == .standard {
            return Color(nsColor: .separatorColor).opacity(colorScheme == .dark ? 0.45 : 0.55)
        }
        return Color(nsColor: theme.palette.divider).opacity(colorScheme == .dark ? 0.65 : 0.8)
    }

    private var groupDivider: some View {
        Rectangle()
            .fill(groupBorderColor.opacity(0.7))
            .frame(height: 1)
            .padding(.horizontal, 12)
    }

    private func settingsRow<Control: View>(
        _ title: String,
        @ViewBuilder control: () -> Control
    ) -> some View {
        HStack(alignment: .center, spacing: 12) {
            Text(title)
                .fixedSize(horizontal: true, vertical: false)
            Spacer(minLength: 12)
            control()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }

    private func settingsNote(_ text: String) -> some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(.dimmed)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
    }

    private func settingsPickerRow<SelectionValue: Hashable, Content: View>(
        _ title: String,
        selection: Binding<SelectionValue>,
        @ViewBuilder content: () -> Content
    ) -> some View {
        HStack(alignment: .center, spacing: 12) {
            Text(title)
                .fixedSize(horizontal: true, vertical: false)
                .accessibilityHidden(true)
            Spacer(minLength: 12)
            Picker(title, selection: selection) {
                content()
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .fixedSize()
            .accessibilityLabel(title)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }

    private var autoUpdateToggleBinding: Binding<Bool> {
        Binding(
            get: { workspace.updates.automaticallyChecks },
            set: { workspace.updates.automaticallyChecks = $0 }
        )
    }

    private var backupToggleBinding: Binding<Bool> {
        Binding(
            get: { backups.isEnabled },
            set: { enabled in
                folderSelectionError = nil
                if enabled {
                    if backups.hasFolder {
                        backups.setEnabled(true)
                        Task { await backups.runAutomaticBackupIfDue() }
                    } else {
                        chooseBackupFolder(enableAfterPicking: true)
                    }
                } else {
                    backups.setEnabled(false)
                }
            }
        )
    }

    @ViewBuilder
    private var backupStatusView: some View {
        VStack(alignment: .leading, spacing: 4) {
            if backups.isBackingUp {
                HStack(spacing: 6) {
                    ProgressView().controlSize(.small)
                    Text("Backing up notepads…")
                        .font(.caption)
                        .foregroundStyle(.dimmed)
                }
            } else if let error = folderSelectionError ?? backups.lastFailureMessage {
                Label(error, systemImage: "exclamationmark.triangle")
                    .font(.caption)
                    .foregroundStyle(errorForegroundStyle)
                    .fixedSize(horizontal: false, vertical: true)
                if let lastSuccess = backups.lastSuccessDate {
                    Text("Last good backup: \(formattedBackupLine(date: lastSuccess, count: backups.lastSuccessCount)).")
                        .font(.caption)
                        .foregroundStyle(.dimmed)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else if let lastSuccess = backups.lastSuccessDate {
                Text("Last backup: \(formattedBackupLine(date: lastSuccess, count: backups.lastSuccessCount)). Keeps the \(backups.retentionLimit) most recent snapshots.")
                    .font(.caption)
                    .foregroundStyle(.dimmed)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("Back up all notepads daily to a folder you choose, such as iCloud Drive or Dropbox. Keeps the \(backups.retentionLimit) most recent snapshots.")
                    .font(.caption)
                    .foregroundStyle(.dimmed)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let summary = backups.lastRestoreSummary {
                Label(summary, systemImage: "checkmark.circle")
                    .font(.caption)
                    .foregroundStyle(.dimmed)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func formattedBackupLine(date: Date, count: Int?) -> String {
        let formattedDate = date.formatted(date: .abbreviated, time: .shortened)
        guard let count else { return formattedDate }
        let noun = count == 1 ? "notepad" : "notepads"
        return "\(formattedDate) (\(count) \(noun))"
    }

    private func chooseBackupFolder(enableAfterPicking: Bool) {
        let panel = NSOpenPanel()
        panel.title = "Choose Backup Folder"
        panel.prompt = "Choose"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        if let current = try? backups.resolveFolder() {
            panel.directoryURL = current
        }
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try backups.chooseFolder(url)
            folderSelectionError = nil
            if enableAfterPicking {
                backups.setEnabled(true)
            }
            if backups.isEnabled {
                Task { await backups.runAutomaticBackupIfDue() }
            }
        } catch {
            folderSelectionError = error.localizedDescription
        }
    }

    private func startRecording() {
        guard let window = NSApp.keyWindow, monitor == nil else { return }
        recordingWindow = window
        recordingHint = "Press a key with at least two modifiers. Esc cancels."
        workspace.isRecordingShortcut = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard event.window === window else { return event }
            if Int(event.keyCode) == kVK_Escape {
                stopRecording()
            } else if let shortcut = GlobalShortcut(event: event) {
                workspace.setShortcut(shortcut)
                stopRecording()
            } else {
                recordingHint = "Use a letter, number, symbol, Space, or arrow with at least two modifiers."
            }
            return nil
        }
        if monitor == nil { stopRecording() }
    }

    private func stopRecording() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        recordingWindow = nil
        recordingHint = nil
        workspace.isRecordingShortcut = false
    }
}

/// Keeps the Settings window title stable and blends the titlebar with custom themes.
private struct SettingsWindowChrome: NSViewRepresentable {
    let title: String
    let theme: ColorTheme

    func makeNSView(context: Context) -> Probe {
        Probe(title: title, theme: theme)
    }

    func updateNSView(_ view: Probe, context: Context) {
        view.title = title
        view.theme = theme
        view.apply()
    }

    final class Probe: NSView {
        var title: String
        var theme: ColorTheme

        init(title: String, theme: ColorTheme) {
            self.title = title
            self.theme = theme
            super.init(frame: .zero)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("Use init(title:theme:)") }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            apply()
            DispatchQueue.main.async { [weak self] in self?.apply() }
        }

        override func layout() {
            super.layout()
            apply()
        }

        func apply() {
            guard let window else { return }
            if window.title != title { window.title = title }
            let isThemed = theme != .standard
            if window.titlebarAppearsTransparent != isThemed {
                window.titlebarAppearsTransparent = isThemed
            }
            let separator: NSTitlebarSeparatorStyle = isThemed ? .none : .automatic
            if window.titlebarSeparatorStyle != separator {
                window.titlebarSeparatorStyle = separator
            }
            let background = isThemed ? theme.palette.windowBackground : NSColor.windowBackgroundColor
            if window.backgroundColor != background {
                window.backgroundColor = background
            }
        }
    }
}

/// A text field with what is wrong with it, if anything, below.
private struct SettingsFieldRow: View {
    let title: String
    @Binding var text: String
    let prompt: String
    var problem: String?
    let errorColor: Color
    /// What the field shows once the user is done with it.
    var cleaned: (String) -> String = { $0 }
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .center, spacing: 12) {
                Text(title)
                    .fixedSize(horizontal: true, vertical: false)
                    .accessibilityHidden(true)
                Spacer(minLength: 12)
                TextField(title, text: $text, prompt: Text(prompt))
                    .textFieldStyle(.roundedBorder)
                    .labelsHidden()
                    .autocorrectionDisabled()
                    .focused($isFocused)
                    .onSubmit(clean)
                    .onChange(of: isFocused) { if !isFocused { clean() } }
                    .onDisappear(perform: clean)
                    .frame(width: 220)
                    .accessibilityLabel(title)
            }
            if let problem {
                Label(problem, systemImage: "exclamationmark.triangle")
                    .font(.caption)
                    .foregroundStyle(errorColor)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }

    private func clean() {
        let cleaned = cleaned(text)
        if cleaned != text { text = cleaned }
    }
}

/// Label on the left, value right-aligned immediately before its stepper.
private struct StepperRow: View {
    let title: String
    @Binding var value: Int
    let range: ClosedRange<Int>
    let valueText: String

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            // The stepper announces the title and value as one adjustable element.
            Text(title)
                .fixedSize(horizontal: true, vertical: false)
                .accessibilityHidden(true)
            Spacer(minLength: 12)
            HStack(spacing: 6) {
                Text(valueText)
                    .monospacedDigit()
                    .foregroundStyle(.dimmed)
                    .accessibilityHidden(true)
                Stepper(title, value: $value, in: range)
                    .labelsHidden()
                    .accessibilityValue(valueText)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }
}

import AppKit
import Carbon
import SwiftUI

struct TallySettings: View {
    let workspace: TallyWorkspace

    @State private var monitor: Any?
    @State private var recordingWindow: NSWindow?
    @State private var recordingHint: String?

    var body: some View {
        @Bindable var preferences = workspace.preferences

        Form {
            Section("General") {
                Picker("Appearance", selection: $preferences.appearance) {
                    ForEach(TallyPreferences.Appearance.allCases) { appearance in
                        Text(appearance.title).tag(appearance)
                    }
                }
                // The window fits its content, but rounding can leave half a point to scroll, which
                // would show a permanent full-height scroll bar.
                .background(ThinScrollersAttachment())
                Picker("Color Theme", selection: $preferences.colorTheme) {
                    ForEach(ColorTheme.allCases) { theme in
                        Label { Text(theme.title) } icon: { Image(nsImage: theme.swatch) }
                            .labelStyle(.titleAndIcon)
                            .tag(theme)
                    }
                }
            }
            Section("Editor") {
                Picker("Font", selection: $preferences.fontFamily) {
                    ForEach(TallyPreferences.EditorFont.allCases) { font in
                        Text(font.title).tag(font)
                    }
                }
                StepperRow(
                    title: "Font Size", value: $preferences.fontSize, range: TallyPreferences.fontSizes,
                    valueText: "\(preferences.fontSize) pt"
                )
            }
            Section("Results") {
                Picker("Number Format", selection: $preferences.numberStyle) {
                    ForEach(TallyPreferences.NumberStyle.allCases) { style in
                        Text(style.title).tag(style)
                    }
                }
                StepperRow(
                    title: "Maximum Decimal Places", value: $preferences.precision, range: TallyPreferences.precisions,
                    valueText: "\(preferences.precision)"
                )
                Picker("Default Currency", selection: $preferences.currency) {
                    ForEach(TallyPreferences.currencies, id: \.self) { code in
                        Text(code).tag(code)
                    }
                }
                Text("Edit → Insert Default Currency adds this code at the selection.")
                    .font(.caption)
                    .foregroundStyle(.dimmed)
            }
            Section("Shortcut") {
                LabeledContent("Show or Hide Full Window") {
                    HStack {
                        Text(workspace.activeShortcut?.label ?? "Off")
                            .monospaced()
                            .foregroundStyle(.dimmed)
                        Button(monitor == nil ? "Record…" : "Cancel") {
                            if monitor == nil { startRecording() } else { stopRecording() }
                        }
                        if preferences.hotKey != nil && monitor == nil {
                            Button("Clear") { workspace.setShortcut(nil) }
                        }
                    }
                }
                if let recordingHint {
                    Text(recordingHint)
                        .font(.caption)
                        .foregroundStyle(.dimmed)
                } else if let error = workspace.shortcutError {
                    Label(error, systemImage: "exclamationmark.triangle")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(preferences.colorTheme == .standard ? .automatic : .hidden)
        .frame(width: 475)
        .fixedSize(horizontal: false, vertical: true)
        .themed(preferences.colorTheme)
        .themedBackground(preferences.colorTheme)
        .onChange(of: preferences.appearance) { workspace.applyAppearance() }
        .onChange(of: preferences.precision) { workspace.updateResultFormat() }
        .onChange(of: preferences.numberStyle) { workspace.updateResultFormat() }
        .onDisappear { stopRecording() }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { notification in
            if let window = notification.object as? NSWindow, window === recordingWindow {
                stopRecording()
            }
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

/// Label on the left, value right-aligned immediately before its stepper. A Stepper whose label is a
/// LabeledContent keeps the value beside the label instead.
private struct StepperRow: View {
    let title: String
    @Binding var value: Int
    let range: ClosedRange<Int>
    let valueText: String

    var body: some View {
        LabeledContent {
            HStack {
                Text(valueText)
                    .monospacedDigit()
                    .foregroundStyle(.dimmed)
                    .accessibilityHidden(true)
                Stepper(title, value: $value, in: range)
                    .labelsHidden()
                    .accessibilityValue(valueText)
            }
        } label: {
            // The stepper announces the title and value as one adjustable element.
            Text(title).accessibilityHidden(true)
        }
    }
}

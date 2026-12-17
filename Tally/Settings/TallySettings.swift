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
            Section("Editor") {
                Picker("Font", selection: $preferences.fontFamily) {
                    ForEach(TallyPreferences.EditorFont.allCases) { font in
                        Text(font.title).tag(font)
                    }
                }
                Stepper(value: $preferences.fontSize, in: TallyPreferences.fontSizes) {
                    LabeledContent("Font Size", value: "\(preferences.fontSize) pt")
                }
            }
            Section("Results") {
                Picker("Number Format", selection: $preferences.numberStyle) {
                    ForEach(TallyPreferences.NumberStyle.allCases) { style in
                        Text(style.title).tag(style)
                    }
                }
                Stepper(value: $preferences.precision, in: TallyPreferences.precisions) {
                    LabeledContent("Maximum Decimal Places", value: "\(preferences.precision)")
                }
                Picker("Default Currency", selection: $preferences.currency) {
                    ForEach(TallyPreferences.currencies, id: \.self) { code in
                        Text(code).tag(code)
                    }
                }
                Text("Edit → Insert Default Currency adds this code at the selection.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Section("Shortcut") {
                LabeledContent("Show or Hide Full Window") {
                    HStack {
                        Text(workspace.activeShortcut?.label ?? "Off")
                            .monospaced()
                            .foregroundStyle(.secondary)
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
                        .foregroundStyle(.secondary)
                } else if let error = workspace.shortcutError {
                    Label(error, systemImage: "exclamationmark.triangle")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 475)
        .fixedSize(horizontal: false, vertical: true)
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

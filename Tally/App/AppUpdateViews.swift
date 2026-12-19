import AppKit
import SwiftUI

/// Subtle outline toolbar button matching Search, Copy or Export, and Settings.
/// Shown only while an unskipped update is available, installing, or failed to install.
struct UpdateToolbarButton: View {
    let workspace: TallyWorkspace
    let theme: ColorTheme

    @State private var isOpen = false

    private var updates: AppUpdateController { workspace.updates }

    var body: some View {
        Button {
            isOpen.toggle()
        } label: {
            Label(labelText, systemImage: "arrow.down.circle")
                .foregroundStyle(iconColor)
        }
        .help(labelText)
        .accessibilityLabel(labelText)
        .popover(isPresented: $isOpen, arrowEdge: .bottom) {
            UpdatePopoverView(updates: updates, theme: theme) {
                isOpen = false
            }
        }
    }

    private var iconColor: AnyShapeStyle {
        if case .installFailed = updates.state {
            return AnyShapeStyle(Color(nsColor: theme.palette.error))
        }
        return AnyShapeStyle(.tint)
    }

    private var labelText: String {
        switch updates.state {
        case .available(let release, _, _):
            "Tally \(release.version.string) is available"
        case .installing(let release, _):
            "Updating to Tally \(release.version.string)…"
        case .installedPendingRelaunch(let release):
            "Tally \(release.version.string) is installed"
        case .installFailed(let release, _):
            "Tally \(release.version.string) update failed"
        default:
            "Check for Updates"
        }
    }
}

/// Standard macOS popover anchored to the toolbar update indicator.
struct UpdatePopoverView: View {
    let updates: AppUpdateController
    let theme: ColorTheme
    let dismiss: () -> Void

    private var errorColor: Color {
        Color(nsColor: theme.palette.error)
    }

    var body: some View {
        UpdateActionContent(
            updates: updates,
            errorColor: errorColor,
            headlineFont: .headline,
            onSkip: dismiss
        )
        .padding(16)
        .frame(width: 326, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .themed(theme)
        .themedBackground(theme)
    }
}

/// Shared update status and action block used in both the toolbar popover and Settings → Updates.
struct UpdateActionContent: View {
    let updates: AppUpdateController
    let errorColor: Color
    var headlineFont: Font = .headline
    var onSkip: (() -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            switch updates.state {
            case .available(let release, let eligibility, _):
                VStack(alignment: .leading, spacing: 3) {
                    Text("Tally \(release.version.string) is available")
                        .font(headlineFont)
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        Text("You have \(updates.currentVersion.string).")
                            .foregroundStyle(.dimmed)
                        Button {
                            updates.openReleaseNotes()
                        } label: {
                            Text("What’s New")
                                .foregroundStyle(.tint)
                        }
                        .buttonStyle(.link)
                    }
                    .font(.subheadline)
                    .lineLimit(1)
                }

                if !eligibility.isEligible, let reason = eligibility.userMessage {
                    Text(reason)
                        .font(.caption)
                        .foregroundStyle(.dimmed)
                        .fixedSize(horizontal: false, vertical: true)
                }

                HStack(spacing: 8) {
                    Spacer(minLength: 0)
                    Button("Skip This Version") {
                        updates.skipAvailableUpdate()
                        onSkip?()
                    }
                    .fixedSize()

                    if eligibility.isEligible {
                        Button {
                            Task { await updates.installAvailableUpdate() }
                        } label: {
                            Text("Update Now").foregroundStyle(.white)
                        }
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut(.defaultAction)
                        .fixedSize()
                    } else {
                        Button {
                            updates.openReleaseNotes()
                        } label: {
                            Text("Open Download Page").foregroundStyle(.white)
                        }
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut(.defaultAction)
                        .fixedSize()
                    }
                }
                .controlSize(.regular)

            case .installing(let release, let phase):
                Text("Updating Tally")
                    .font(headlineFont)
                UpdateProgressView(phase: phase, version: release.version.string)
                HStack {
                    Spacer(minLength: 0)
                    Button("Cancel") {
                        updates.cancelInstall()
                    }
                    .disabled(!updates.canCancelInstall)
                    .fixedSize()
                }
                .controlSize(.regular)

            case .installedPendingRelaunch(let release):
                Text("Update Installed")
                    .font(headlineFont)
                Text("Tally \(release.version.string) is installed. Quit and reopen Tally to finish.")
                    .font(.subheadline)
                    .foregroundStyle(.dimmed)
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    Spacer(minLength: 0)
                    Button {
                        updates.relaunchInstalledUpdate()
                    } label: {
                        Text("Quit and Reopen").foregroundStyle(.white)
                    }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                    .fixedSize()
                }
                .controlSize(.regular)

            case .installFailed(_, let message):
                Text("Update Failed")
                    .font(headlineFont)
                Label(message, systemImage: "exclamationmark.triangle")
                    .font(.callout)
                    .foregroundStyle(errorColor)
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    Spacer(minLength: 0)
                    Button {
                        Task { await updates.installAvailableUpdate() }
                    } label: {
                        Text("Try Again").foregroundStyle(.white)
                    }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                    .fixedSize()
                }
                .controlSize(.regular)

            case .idle:
                Text("Click Check Now to look for a newer version on GitHub.")
                    .font(.caption)
                    .foregroundStyle(.dimmed)
                    .fixedSize(horizontal: false, vertical: true)

            case .checking:
                HStack(spacing: 6) {
                    ProgressView().controlSize(.small)
                    Text("Checking for updates…")
                        .font(.callout)
                        .foregroundStyle(.dimmed)
                }

            case .upToDate(let version, _):
                Label("Tally \(version.string) is up to date.", systemImage: "checkmark.circle")
                    .font(.callout)
                    .foregroundStyle(.dimmed)

            case .checkFailed(let message):
                Label(message, systemImage: "exclamationmark.triangle")
                    .font(.callout)
                    .foregroundStyle(errorColor)
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    Spacer(minLength: 0)
                    Button("Check Again") {
                        Task { await updates.checkManually() }
                    }
                    .fixedSize()
                }
                .controlSize(.regular)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Linear progress bar with a short status line while downloading and installing.
struct UpdateProgressView: View {
    let phase: UpdateInstallPhase
    let version: String

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            switch phase {
            case .downloading(let progress):
                if let fraction = progress.fractionCompleted {
                    ProgressView(value: fraction)
                        .progressViewStyle(.linear)
                    Text("Downloading Tally \(version)… \(Int((fraction * 100).rounded()))%")
                        .font(.caption)
                        .foregroundStyle(.dimmed)
                        .monospacedDigit()
                } else {
                    ProgressView()
                        .progressViewStyle(.linear)
                    Text("Downloading Tally \(version)…")
                        .font(.caption)
                        .foregroundStyle(.dimmed)
                }
            case .verifying:
                ProgressView()
                    .progressViewStyle(.linear)
                Text("Verifying download…")
                    .font(.caption)
                    .foregroundStyle(.dimmed)
            case .mounting:
                ProgressView()
                    .progressViewStyle(.linear)
                Text("Opening disk image…")
                    .font(.caption)
                    .foregroundStyle(.dimmed)
            case .installing:
                ProgressView()
                    .progressViewStyle(.linear)
                Text("Installing Tally \(version)…")
                    .font(.caption)
                    .foregroundStyle(.dimmed)
            case .relaunching:
                ProgressView()
                    .progressViewStyle(.linear)
                Text("Relaunching Tally…")
                    .font(.caption)
                    .foregroundStyle(.dimmed)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Compact status and action row rendered inside the Updates tab in Settings.
struct UpdateSettingsStatusRow: View {
    let updates: AppUpdateController
    let errorColor: Color

    var body: some View {
        UpdateActionContent(
            updates: updates,
            errorColor: errorColor,
            headlineFont: .callout.weight(.semibold)
        )
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
    }
}

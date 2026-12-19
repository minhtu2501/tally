import AppKit
import Foundation
import Observation

enum AppUpdateState: Equatable {
    case idle
    case checking(manual: Bool)
    case upToDate(version: AppVersion, manual: Bool)
    case available(AppUpdateRelease, eligibility: SelfReplaceEligibility, wasSkipped: Bool)
    case installing(AppUpdateRelease, phase: UpdateInstallPhase)
    case installedPendingRelaunch(AppUpdateRelease)
    case checkFailed(message: String)
    case installFailed(AppUpdateRelease, message: String)
}

/// Coordinates automatic (24-hour throttled) and manual GitHub update checks, skipped versions,
/// and verified one-click self-replacement with relaunch.
@MainActor
@Observable
final class AppUpdateController {
    nonisolated static let defaultCheckInterval: TimeInterval = 24 * 60 * 60
    nonisolated static let defaultFailureCooldown: TimeInterval = 60 * 60
    nonisolated static let defaultRelaunchGracePeriod: Duration = .seconds(3)

    let preferences: TallyPreferences
    let currentVersion: AppVersion
    let checkInterval: TimeInterval

    private(set) var state: AppUpdateState = .idle

    @ObservationIgnored private let releaseSource: any UpdateReleaseSource
    @ObservationIgnored private let installer: AppUpdateInstaller
    @ObservationIgnored private let now: @Sendable () -> Date
    @ObservationIgnored private let failureCooldown: TimeInterval
    @ObservationIgnored private let relaunchGracePeriod: Duration
    @ObservationIgnored private let prepareForRelaunch: @MainActor () -> Bool
    @ObservationIgnored private let terminate: @MainActor () -> Void
    @ObservationIgnored private let openURL: @MainActor (URL) -> Void

    @ObservationIgnored private var inFlightCheck: Task<Void, Never>?
    @ObservationIgnored private var inFlightInstall: Task<Bool, Never>?
    @ObservationIgnored private var relaunchGraceTask: Task<Void, Never>?
    @ObservationIgnored private var scheduleTask: Task<Void, Never>?
    @ObservationIgnored private var wakeTask: Task<Void, Never>?
    @ObservationIgnored private var wakeObserver: (any NSObjectProtocol)?
    @ObservationIgnored private var wakeNotifications: NotificationCenter?
    @ObservationIgnored private var lastAutomaticFailureDate: Date?

    var automaticallyChecks: Bool {
        get { preferences.automaticallyCheckForUpdates }
        set {
            preferences.automaticallyCheckForUpdates = newValue
            if newValue, isScheduling {
                Task { [weak self] in
                    await self?.checkAutomaticallyIfDue()
                }
            }
        }
    }

    var isScheduling: Bool { scheduleTask != nil }
    var lastCheckDate: Date? { preferences.lastUpdateCheckDate }

    var isChecking: Bool {
        if case .checking = state { return true }
        return false
    }

    var isInstalling: Bool {
        if case .installing = state { return true }
        return false
    }

    var isPendingRelaunch: Bool {
        if case .installedPendingRelaunch = state { return true }
        return false
    }

    var isBusy: Bool { isChecking || isInstalling }

    /// An unskipped available release for subtle non-modal chrome (toolbar / quick menu).
    var toolbarAvailableRelease: AppUpdateRelease? {
        switch state {
        case .available(let release, _, let wasSkipped) where !wasSkipped:
            release
        case .installing(let release, _), .installedPendingRelaunch(let release), .installFailed(let release, _):
            release
        default:
            nil
        }
    }

    var showsToolbarIndicator: Bool {
        toolbarAvailableRelease != nil
    }

    /// Release currently shown in Settings (including a previously skipped release after a manual check).
    var presentedRelease: AppUpdateRelease? {
        switch state {
        case .available(let release, _, _), .installing(let release, _), .installedPendingRelaunch(let release), .installFailed(let release, _):
            release
        default:
            nil
        }
    }

    init(
        preferences: TallyPreferences,
        currentVersion: AppVersion? = nil,
        releaseSource: any UpdateReleaseSource = GitHubReleaseSource(),
        installer: AppUpdateInstaller = AppUpdateInstaller(),
        checkInterval: TimeInterval = AppUpdateController.defaultCheckInterval,
        failureCooldown: TimeInterval = AppUpdateController.defaultFailureCooldown,
        relaunchGracePeriod: Duration = AppUpdateController.defaultRelaunchGracePeriod,
        now: @escaping @Sendable () -> Date = { .now },
        prepareForRelaunch: @escaping @MainActor () -> Bool = { true },
        terminate: @escaping @MainActor () -> Void = { NSApp.terminate(nil) },
        openURL: @escaping @MainActor (URL) -> Void = { NSWorkspace.shared.open($0) }
    ) {
        self.preferences = preferences
        self.currentVersion = currentVersion ?? installer.environment.currentVersion()
        self.releaseSource = releaseSource
        self.installer = installer
        self.checkInterval = checkInterval
        self.failureCooldown = failureCooldown
        self.relaunchGracePeriod = relaunchGracePeriod
        self.now = now
        self.prepareForRelaunch = prepareForRelaunch
        self.terminate = terminate
        self.openURL = openURL
    }

    deinit {
        scheduleTask?.cancel()
        wakeTask?.cancel()
        relaunchGraceTask?.cancel()
        if let wakeObserver, let wakeNotifications {
            wakeNotifications.removeObserver(wakeObserver)
        }
    }

    /// Whether an automatic background check is due right now (respects the user toggle and 24-hour throttle).
    func isAutomaticCheckDue() -> Bool {
        guard preferences.automaticallyCheckForUpdates, !isBusy, !isPendingRelaunch else { return false }
        let current = now()
        if let lastCheck = preferences.lastUpdateCheckDate {
            let elapsed = current.timeIntervalSince(lastCheck)
            if elapsed >= 0 && elapsed < checkInterval {
                return false
            }
        }
        if let lastFailure = lastAutomaticFailureDate {
            let elapsed = current.timeIntervalSince(lastFailure)
            if elapsed >= 0 && elapsed < failureCooldown {
                return false
            }
        }
        return true
    }

    /// Starts launch, periodic, and post-wake automatic checks.
    func keepUpdatesCurrent(
        every interval: Duration = .seconds(60 * 60),
        afterWake delay: Duration = .seconds(15),
        notifications: NotificationCenter = NSWorkspace.shared.notificationCenter
    ) {
        stopScheduling()
        wakeNotifications = notifications

        scheduleTask = Task { [weak self] in
            await self?.checkAutomaticallyIfDue()
            while !Task.isCancelled {
                try? await Task.sleep(for: interval)
                guard !Task.isCancelled, let self else { return }
                await self.checkAutomaticallyIfDue()
            }
        }

        wakeObserver = notifications.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.wakeTask?.cancel()
                self.wakeTask = Task { [weak self] in
                    try? await Task.sleep(for: delay)
                    guard !Task.isCancelled else { return }
                    await self?.checkAutomaticallyIfDue()
                }
            }
        }
    }

    func stopScheduling() {
        scheduleTask?.cancel()
        scheduleTask = nil
        wakeTask?.cancel()
        wakeTask = nil
        if let wakeObserver, let wakeNotifications {
            wakeNotifications.removeObserver(wakeObserver)
        }
        wakeObserver = nil
        wakeNotifications = nil
    }

    /// Checks for updates automatically if enabled and at least 24 hours have passed since the last check.
    /// Silent on failure (offline, rate-limited, etc.) and hides versions the user skipped.
    @discardableResult
    func checkAutomaticallyIfDue() async -> Bool {
        guard isAutomaticCheckDue() else { return false }
        await performCheck(manual: false)
        return true
    }

    /// Checks on demand. Always reports up to date, update available (even if previously skipped),
    /// or why the check failed.
    func checkManually() async {
        guard !isInstalling, !isPendingRelaunch else { return }
        if let inFlightCheck {
            await inFlightCheck.value
            // If an automatic check was in flight and stayed silent/idle or hid a skipped version,
            // run the manual check so the user gets an explicit answer.
            if case .idle = state {
                await performCheck(manual: true)
            } else if case .upToDate(let version, false) = state {
                state = .upToDate(version: version, manual: true)
            }
            return
        }
        await performCheck(manual: true)
    }

    /// Downloads, verifies, swaps, and relaunches the available update.
    @discardableResult
    func installAvailableUpdate() async -> Bool {
        guard !isInstalling, !isPendingRelaunch else { return false }
        let release: AppUpdateRelease
        switch state {
        case .available(let candidate, _, _), .installFailed(let candidate, _):
            release = candidate
        default:
            return false
        }

        let eligibility = installer.checkEligibility()
        guard eligibility.isEligible else {
            state = .available(release, eligibility: eligibility, wasSkipped: false)
            return false
        }

        let task = Task<Bool, Never> { @MainActor in
            self.state = .installing(release, phase: .downloading(UpdateDownloadProgress(bytesWritten: 0, totalBytes: nil)))
            let installer = self.installer
            do {
                try await installer.install(
                    release: release,
                    onPhase: { [weak self] phase in
                        Task { @MainActor [weak self] in
                            guard let self else { return }
                            if case .installing(let active, _) = self.state, active == release {
                                self.state = .installing(release, phase: phase)
                            }
                        }
                    },
                    beforeSwap: { @MainActor [weak self] in
                        self?.prepareForRelaunch() ?? false
                    }
                )
                self.preferences.skippedUpdateVersion = nil
                self.state = .installing(release, phase: .relaunching)
                self.startRelaunchGraceTimer(for: release)
                self.terminate()
                return true
            } catch is CancellationError {
                self.state = .available(release, eligibility: self.installer.checkEligibility(), wasSkipped: false)
                return false
            } catch let error as AppUpdateInstallError {
                if case .cannotSelfReplace(let updatedEligibility) = error {
                    self.state = .available(release, eligibility: updatedEligibility, wasSkipped: false)
                } else if case .relaunchFailed = error {
                    // Bundle is already replaced on disk; transition directly to pending relaunch so
                    // another Update Now cannot run against the replaced bundle.
                    self.preferences.skippedUpdateVersion = nil
                    self.state = .installedPendingRelaunch(release)
                } else {
                    self.state = .installFailed(release, message: error.localizedDescription)
                }
                return false
            } catch {
                if Task.isCancelled {
                    self.state = .available(release, eligibility: self.installer.checkEligibility(), wasSkipped: false)
                } else {
                    self.state = .installFailed(release, message: error.localizedDescription)
                }
                return false
            }
        }

        inFlightInstall = task
        let succeeded = await task.value
        inFlightInstall = nil
        return succeeded
    }

    var canCancelInstall: Bool {
        guard case .installing(_, let phase) = state else { return false }
        switch phase {
        case .downloading, .verifying, .mounting:
            return true
        case .installing, .relaunching:
            return false
        }
    }

    func cancelInstall() {
        guard canCancelInstall else { return }
        inFlightInstall?.cancel()
    }

    /// Schedules a fresh detached relaunch helper and requests termination again after the bundle was already swapped.
    func relaunchInstalledUpdate() {
        guard case .installedPendingRelaunch(let release) = state else { return }
        guard prepareForRelaunch() else { return }
        try? installer.scheduleRelaunch()
        startRelaunchGraceTimer(for: release)
        terminate()
    }

    func skipAvailableUpdate() {
        guard let release = presentedRelease, !isInstalling, !isPendingRelaunch else { return }
        preferences.skippedUpdateVersion = release.version.string
        state = .idle
    }

    private func startRelaunchGraceTimer(for release: AppUpdateRelease) {
        relaunchGraceTask?.cancel()
        let grace = relaunchGracePeriod
        relaunchGraceTask = Task { [weak self] in
            try? await Task.sleep(for: grace)
            guard !Task.isCancelled, let self else { return }
            if case .installing(let active, .relaunching) = self.state, active == release {
                self.state = .installedPendingRelaunch(release)
            }
        }
    }

    func dismissInstallError() {
        if case .installFailed(let release, _) = state {
            state = .available(release, eligibility: installer.checkEligibility(), wasSkipped: false)
        }
    }

    func openReleaseNotes() {
        let url = presentedRelease?.releasePageURL ?? AppUpdateConfiguration.releasesPageURL
        openURL(url)
    }

    // MARK: - Private

    private func performCheck(manual: Bool) async {
        guard inFlightCheck == nil, !isInstalling else { return }

        let previousState = state
        if manual {
            state = .checking(manual: true)
        } else {
            // Keep any already-shown update intact while checking in the background.
            if case .idle = state {
                state = .checking(manual: false)
            }
        }

        let source = releaseSource
        let task = Task<Void, Never> { @MainActor in
            let timestamp = self.now()
            do {
                let release = try await source.fetchLatestRelease()
                self.preferences.lastUpdateCheckDate = timestamp
                self.lastAutomaticFailureDate = nil

                if release.version > self.currentVersion {
                    let skipped = self.preferences.skippedUpdateVersion.flatMap(AppVersion.init)
                    let isSkipped = skipped == release.version
                    if isSkipped && !manual {
                        // Skipped versions stay hidden on automatic checks.
                        self.state = .idle
                    } else {
                        let eligibility = self.installer.checkEligibility()
                        self.state = .available(release, eligibility: eligibility, wasSkipped: isSkipped)
                    }
                } else {
                    // Never offer a downgrade or reinstall of the same version.
                    self.state = .upToDate(version: self.currentVersion, manual: manual)
                }
            } catch AppUpdateCheckError.payload(.draftRelease), AppUpdateCheckError.payload(.prerelease) {
                self.preferences.lastUpdateCheckDate = timestamp
                self.lastAutomaticFailureDate = nil
                self.state = manual ? .upToDate(version: self.currentVersion, manual: true) : .idle
            } catch {
                if manual {
                    self.state = .checkFailed(message: error.localizedDescription)
                } else {
                    // Automatic check failures stay silent and preserve any prior state.
                    self.lastAutomaticFailureDate = timestamp
                    if case .checking = self.state {
                        self.state = previousState
                    }
                }
            }
        }

        inFlightCheck = task
        await task.value
        inFlightCheck = nil
    }
}

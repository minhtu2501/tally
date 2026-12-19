import CryptoKit
import Foundation

enum AppUpdateConfiguration {
    static let repositoryHost = "github.com"
    static let repositoryPath = "/minhtu2501/tally"
    static let latestReleaseURL = URL(string: "https://github.com/minhtu2501/tally/releases/latest")!
    static let releasesPageURL = URL(string: "https://github.com/minhtu2501/tally/releases")!
    static let expectedBundleIdentifier = "io.github.minhtu2501.tally"
    static let expectedAppName = "Tally.app"
    /// Generic User-Agent with no macOS version, hardware, or user identifier.
    static let userAgent = "TallyUpdater/1.0"
}

enum AppUpdateCheckError: LocalizedError, Equatable, Sendable {
    case offline
    case noPublishedRelease
    case insecureRedirect
    case invalidRedirect
    case invalidVersion(String)
    case httpStatus(Int)
    case network(String)

    var errorDescription: String? {
        switch self {
        case .offline:
            "Couldn’t reach GitHub. Check your internet connection and try again."
        case .noPublishedRelease:
            "No published Tally release was found on GitHub."
        case .insecureRedirect:
            "GitHub redirected the update check to an insecure address."
        case .invalidRedirect:
            "GitHub returned an unexpected release redirect."
        case .invalidVersion(let tag):
            "Couldn’t read the release version from “\(tag)”."
        case .httpStatus(let code):
            "GitHub answered with status \(code)."
        case .network(let message):
            message
        }
    }
}

enum SelfReplaceEligibility: Equatable, Sendable {
    case eligible
    case translocated
    case readOnlyVolume
    case notWritable(directoryPath: String)
    case invalidBundleLocation(String)

    var isEligible: Bool {
        self == .eligible
    }

    var userMessage: String? {
        switch self {
        case .eligible:
            nil
        case .translocated:
            "macOS is running Tally from a temporary translocated location, so it can’t update itself here. Move Tally to Applications and reopen it, or download the update from GitHub."
        case .readOnlyVolume:
            "Tally is running from a read-only disk image or volume and can’t update itself here. Move Tally to Applications, or download the update from GitHub."
        case .notWritable:
            "Tally doesn’t have permission to replace itself in its current folder. Open the release page to download the update manually."
        case .invalidBundleLocation(let reason):
            reason
        }
    }
}

struct UpdateDownloadProgress: Equatable, Sendable {
    let bytesWritten: Int64
    let totalBytes: Int64?

    var fractionCompleted: Double? {
        guard let totalBytes, totalBytes > 0 else { return nil }
        return min(max(Double(bytesWritten) / Double(totalBytes), 0), 1)
    }
}

enum UpdateInstallPhase: Equatable, Sendable {
    case downloading(UpdateDownloadProgress)
    case verifying
    case mounting
    case installing
    case relaunching
}

enum AppUpdateInstallError: LocalizedError, Equatable, Sendable {
    case cannotSelfReplace(SelfReplaceEligibility)
    case unsavedNotes
    case insecureRedirect
    case missingAsset(fileName: String)
    case downloadFailed(String)
    case invalidChecksumFile
    case checksumMismatch(expected: String, actual: String)
    case mountFailed(String)
    case missingAppInImage
    case unexpectedBundleIdentifier(found: String?, expected: String)
    case invalidBundleVersion
    case bundleVersionNotNewer(found: String, current: String)
    case bundleVersionMismatch(found: String, expected: String)
    case invalidCodeSignature(String)
    case copyFailed(String)
    case swapFailed(reason: String, restored: Bool)
    case swapFailedRestoreFailed(reason: String, backupPath: String)
    case relaunchFailed(String)

    var errorDescription: String? {
        switch self {
        case .cannotSelfReplace(let eligibility):
            eligibility.userMessage ?? "Tally can’t update itself at its current location."
        case .unsavedNotes:
            "Some notepads have unsaved changes. Save your notepads before updating Tally."
        case .insecureRedirect:
            "The update download tried to redirect to an insecure address."
        case .missingAsset(let fileName):
            "The release doesn’t include \(fileName). Your current copy of Tally wasn’t changed."
        case .downloadFailed(let message):
            "Couldn’t download the update. \(message)"
        case .invalidChecksumFile:
            "The published SHA-256 checksum file isn’t valid."
        case .checksumMismatch:
            "The downloaded update didn’t match its published SHA-256 checksum. Your current copy of Tally wasn’t changed."
        case .mountFailed(let detail):
            detail.isEmpty ? "Couldn’t open the downloaded disk image." : "Couldn’t open the downloaded disk image: \(detail)"
        case .missingAppInImage:
            "The downloaded disk image doesn’t contain Tally.app."
        case .unexpectedBundleIdentifier:
            "The downloaded app doesn’t match Tally’s bundle identifier."
        case .invalidBundleVersion:
            "Couldn’t read the version of the downloaded app."
        case .bundleVersionNotNewer(let found, let current):
            "The downloaded app is version \(found), which isn’t newer than your current version (\(current))."
        case .bundleVersionMismatch(let found, let expected):
            "The downloaded app is version \(found), not the advertised version \(expected). Your current copy of Tally wasn’t changed."
        case .invalidCodeSignature:
            "The downloaded app failed macOS code signature verification. Your current copy of Tally wasn’t changed."
        case .copyFailed(let detail):
            detail.isEmpty ? "Couldn’t copy the updated app into place." : "Couldn’t copy the updated app: \(detail)"
        case .swapFailed(let reason, let restored):
            if restored {
                "Couldn’t replace Tally (\(reason)). Your previous copy is back in place."
            } else {
                "Couldn’t replace Tally (\(reason))."
            }
        case .swapFailedRestoreFailed(let reason, let backupPath):
            "Couldn’t replace Tally (\(reason)), and your previous copy couldn’t be restored automatically. It is preserved at \(backupPath)."
        case .relaunchFailed:
            "The update was installed, but Tally couldn’t relaunch automatically. Quit and reopen Tally to finish updating."
        }
    }
}

struct CommandResult: Equatable, Sendable {
    let status: Int32
    let stdout: String
    let stderr: String
}

protocol UpdateReleaseSource: Sendable {
    func fetchLatestRelease() async throws -> AppUpdateRelease
}

protocol UpdateDownloadClient: Sendable {
    func downloadText(from url: URL) async throws -> String
    func downloadFile(
        from url: URL,
        to destination: URL,
        onProgress: @escaping @Sendable (UpdateDownloadProgress) -> Void
    ) async throws
}

/// Plain GET client for GitHub's latest release redirect. Does not follow redirects,
/// sends no cookies, and uses only a generic User-Agent.
struct GitHubReleaseSource: UpdateReleaseSource {
    typealias Transport = @Sendable (URLRequest) async throws -> (Data, URLResponse)

    let releaseURL: URL
    private let transport: Transport

    init(
        releaseURL: URL = AppUpdateConfiguration.latestReleaseURL,
        transport: @escaping Transport = { try await GitHubReleaseSource.liveTransport($0) }
    ) {
        self.releaseURL = releaseURL
        self.transport = transport
    }

    static func makeRequest(url: URL = AppUpdateConfiguration.latestReleaseURL) -> URLRequest {
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        request.httpMethod = "GET"
        request.httpShouldHandleCookies = false
        request.setValue(AppUpdateConfiguration.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("en", forHTTPHeaderField: "Accept-Language")
        return request
    }

    func fetchLatestRelease() async throws -> AppUpdateRelease {
        guard releaseURL.scheme?.lowercased() == "https" else {
            throw AppUpdateCheckError.insecureRedirect
        }
        let request = Self.makeRequest(url: releaseURL)
        let response: URLResponse
        do {
            (_, response) = try await transport(request)
        } catch let error as URLError {
            switch error.code {
            case .notConnectedToInternet, .networkConnectionLost, .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed, .timedOut:
                throw AppUpdateCheckError.offline
            default:
                throw AppUpdateCheckError.network(error.localizedDescription)
            }
        } catch {
            throw AppUpdateCheckError.network(error.localizedDescription)
        }

        guard let http = response as? HTTPURLResponse else {
            throw AppUpdateCheckError.network("GitHub returned an invalid response.")
        }

        switch http.statusCode {
        case 301, 302, 303, 307, 308:
            return try GitHubReleaseRedirectParser.parse(location: http.value(forHTTPHeaderField: "Location"))
        case 200..<300:
            throw AppUpdateCheckError.noPublishedRelease
        default:
            throw AppUpdateCheckError.httpStatus(http.statusCode)
        }
    }

    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.httpCookieAcceptPolicy = .never
        configuration.urlCache = nil
        return URLSession(configuration: configuration, delegate: NoRedirectDelegate(), delegateQueue: nil)
    }()

    static func liveTransport(_ request: URLRequest) async throws -> (Data, URLResponse) {
        try await session.data(for: request)
    }
}

/// Stops at the first HTTP redirect so the caller can validate the `Location` header directly.
private final class NoRedirectDelegate: NSObject, URLSessionTaskDelegate, Sendable {
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}

/// Refuses any HTTP redirect that downgrades away from HTTPS.
private final class HTTPSOnlyRedirectDelegate: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    private let lock = NSLock()
    private var rejectedInsecureRedirect = false

    var wasInsecureRedirectRejected: Bool {
        lock.withLock { rejectedInsecureRedirect }
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        guard request.url?.scheme?.lowercased() == "https" else {
            lock.withLock { rejectedInsecureRedirect = true }
            completionHandler(nil)
            return
        }
        var sanitized = request
        sanitized.httpShouldHandleCookies = false
        sanitized.setValue(AppUpdateConfiguration.userAgent, forHTTPHeaderField: "User-Agent")
        sanitized.setValue("en", forHTTPHeaderField: "Accept-Language")
        completionHandler(sanitized)
    }
}

struct LiveUpdateDownloadClient: UpdateDownloadClient {
    private let makeSessionConfiguration: @Sendable () -> URLSessionConfiguration

    init(makeSessionConfiguration: @escaping @Sendable () -> URLSessionConfiguration = { .ephemeral }) {
        self.makeSessionConfiguration = makeSessionConfiguration
    }

    static func makeRequest(url: URL) -> URLRequest {
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 60)
        request.httpMethod = "GET"
        request.httpShouldHandleCookies = false
        request.setValue(AppUpdateConfiguration.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("en", forHTTPHeaderField: "Accept-Language")
        return request
    }

    private func buildConfiguration() -> URLSessionConfiguration {
        let configuration = makeSessionConfiguration()
        configuration.httpCookieStorage = nil
        configuration.httpCookieAcceptPolicy = .never
        configuration.urlCache = nil
        return configuration
    }

    private static func assetFileName(for url: URL) -> String {
        let name = url.lastPathComponent
        return name.isEmpty || name == "/" ? url.absoluteString : name
    }

    func downloadText(from url: URL) async throws -> String {
        guard url.scheme?.lowercased() == "https" else {
            throw AppUpdateInstallError.insecureRedirect
        }
        let delegate = HTTPSOnlyRedirectDelegate()
        let session = URLSession(configuration: buildConfiguration(), delegate: delegate, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }

        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await session.data(for: Self.makeRequest(url: url))
        } catch {
            if delegate.wasInsecureRedirectRejected {
                throw AppUpdateInstallError.insecureRedirect
            }
            throw AppUpdateInstallError.downloadFailed(error.localizedDescription)
        }
        if delegate.wasInsecureRedirectRejected {
            throw AppUpdateInstallError.insecureRedirect
        }
        guard let http = response as? HTTPURLResponse else {
            throw AppUpdateInstallError.downloadFailed("Server answered with status 0.")
        }
        if http.statusCode == 404 {
            throw AppUpdateInstallError.missingAsset(fileName: Self.assetFileName(for: url))
        }
        guard (200..<300).contains(http.statusCode) else {
            throw AppUpdateInstallError.downloadFailed("Server answered with status \(http.statusCode).")
        }
        guard let text = String(data: data, encoding: .utf8) else {
            throw AppUpdateInstallError.invalidChecksumFile
        }
        return text
    }

    func downloadFile(
        from url: URL,
        to destination: URL,
        onProgress: @escaping @Sendable (UpdateDownloadProgress) -> Void
    ) async throws {
        guard url.scheme?.lowercased() == "https" else {
            throw AppUpdateInstallError.insecureRedirect
        }
        let delegate = FileDownloadDelegate(
            requestedFileName: Self.assetFileName(for: url),
            destination: destination,
            onProgress: onProgress
        )
        let session = URLSession(configuration: buildConfiguration(), delegate: delegate, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }

        let task = session.downloadTask(with: Self.makeRequest(url: url))
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                delegate.start(task: task, continuation: continuation)
            }
        } onCancel: {
            task.cancel()
        }
    }
}

private final class FileDownloadDelegate: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let lock = NSLock()
    private let requestedFileName: String
    private let destination: URL
    private let onProgress: @Sendable (UpdateDownloadProgress) -> Void
    private var continuation: CheckedContinuation<Void, Error>?
    private var rejectedInsecureRedirect = false

    init(
        requestedFileName: String,
        destination: URL,
        onProgress: @escaping @Sendable (UpdateDownloadProgress) -> Void
    ) {
        self.requestedFileName = requestedFileName
        self.destination = destination
        self.onProgress = onProgress
    }

    func start(task: URLSessionDownloadTask, continuation: CheckedContinuation<Void, Error>) {
        lock.withLock { self.continuation = continuation }
        task.resume()
    }

    private func finish(_ result: Result<Void, Error>) {
        let pending: CheckedContinuation<Void, Error>? = lock.withLock {
            let value = continuation
            continuation = nil
            return value
        }
        switch result {
        case .success: pending?.resume()
        case .failure(let error): pending?.resume(throwing: error)
        }
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        guard request.url?.scheme?.lowercased() == "https" else {
            lock.withLock { rejectedInsecureRedirect = true }
            completionHandler(nil)
            return
        }
        var sanitized = request
        sanitized.httpShouldHandleCookies = false
        sanitized.setValue(AppUpdateConfiguration.userAgent, forHTTPHeaderField: "User-Agent")
        sanitized.setValue("en", forHTTPHeaderField: "Accept-Language")
        completionHandler(sanitized)
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        let total = totalBytesExpectedToWrite > 0 ? totalBytesExpectedToWrite : nil
        onProgress(UpdateDownloadProgress(bytesWritten: totalBytesWritten, totalBytes: total))
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        if lock.withLock({ rejectedInsecureRedirect }) {
            finish(.failure(AppUpdateInstallError.insecureRedirect))
            return
        }
        guard let http = downloadTask.response as? HTTPURLResponse else {
            finish(.failure(AppUpdateInstallError.downloadFailed("Invalid server response.")))
            return
        }
        if http.statusCode == 404 {
            finish(.failure(AppUpdateInstallError.missingAsset(fileName: requestedFileName)))
            return
        }
        guard (200..<300).contains(http.statusCode) else {
            finish(.failure(AppUpdateInstallError.downloadFailed("Server answered with status \(http.statusCode).")))
            return
        }
        do {
            if FileManager.default.fileExists(atPath: destination.path) {
                try FileManager.default.removeItem(at: destination)
            }
            try FileManager.default.moveItem(at: location, to: destination)
            finish(.success(()))
        } catch {
            finish(.failure(AppUpdateInstallError.downloadFailed(error.localizedDescription)))
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let error else { return }
        let insecure = lock.withLock { rejectedInsecureRedirect }
        if insecure {
            finish(.failure(AppUpdateInstallError.insecureRedirect))
            return
        }
        if let urlError = error as? URLError, urlError.code == .cancelled {
            finish(.failure(CancellationError()))
            return
        }
        finish(.failure(AppUpdateInstallError.downloadFailed(error.localizedDescription)))
    }
}

struct UpdateInstallEnvironment: Sendable {
    var runningAppURL: @Sendable () -> URL
    var currentVersion: @Sendable () -> AppVersion
    var expectedBundleIdentifier: String
    var expectedAppName: String
    var temporaryRoot: @Sendable () -> URL
    var checkEligibility: @Sendable (URL) -> SelfReplaceEligibility
    var moveItem: @Sendable (URL, URL) throws -> Void
    var runCommand: @Sendable (_ executable: String, _ arguments: [String]) throws -> CommandResult
    var relaunch: @Sendable (_ appURL: URL, _ currentPID: Int32) throws -> Void
    var currentPID: @Sendable () -> Int32

    static let live = UpdateInstallEnvironment(
        runningAppURL: { Bundle.main.bundleURL },
        currentVersion: {
            let raw = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.0.0"
            return AppVersion(raw) ?? AppVersion("0.0.0")!
        },
        expectedBundleIdentifier: AppUpdateConfiguration.expectedBundleIdentifier,
        expectedAppName: AppUpdateConfiguration.expectedAppName,
        temporaryRoot: { FileManager.default.temporaryDirectory },
        checkEligibility: { AppUpdateInstaller.defaultCheckEligibility(for: $0) },
        moveItem: { source, destination in
            try FileManager.default.moveItem(at: source, to: destination)
        },
        runCommand: { try AppUpdateInstaller.liveRunCommand(executable: $0, arguments: $1) },
        relaunch: { try AppUpdateInstaller.liveRelaunch(appURL: $0, currentPID: $1) },
        currentPID: { ProcessInfo.processInfo.processIdentifier }
    )
}

/// Downloads, verifies, mounts, inspects, swaps (with rollback), cleans up, and relaunches Tally.
struct AppUpdateInstaller: Sendable {
    let downloader: any UpdateDownloadClient
    let environment: UpdateInstallEnvironment

    init(
        downloader: any UpdateDownloadClient = LiveUpdateDownloadClient(),
        environment: UpdateInstallEnvironment = .live
    ) {
        self.downloader = downloader
        self.environment = environment
    }

    func checkEligibility() -> SelfReplaceEligibility {
        environment.checkEligibility(environment.runningAppURL())
    }

    func scheduleRelaunch() throws {
        let targetURL = environment.runningAppURL().standardizedFileURL
        do {
            try environment.relaunch(targetURL, environment.currentPID())
        } catch {
            throw AppUpdateInstallError.relaunchFailed(error.localizedDescription)
        }
    }

    /// Runs the full update pipeline off the main actor. On success, the new bundle is in place
    /// at `runningAppURL`, temp files and DMG mounts are cleaned up, and `relaunch` has been scheduled.
    func install(
        release: AppUpdateRelease,
        onPhase: @escaping @Sendable (UpdateInstallPhase) -> Void,
        beforeSwap: @escaping @Sendable () async -> Bool = { true }
    ) async throws {
        let targetURL = environment.runningAppURL().standardizedFileURL
        let eligibility = environment.checkEligibility(targetURL)
        guard eligibility.isEligible else {
            throw AppUpdateInstallError.cannotSelfReplace(eligibility)
        }

        let currentVersion = environment.currentVersion()
        let workDir = environment.temporaryRoot()
            .appending(path: "tally-update-\(UUID().uuidString)", directoryHint: .isDirectory)
        let mountPoint = workDir.appending(path: "mount", directoryHint: .isDirectory)
        let dmgURL = workDir.appending(path: release.dmgFileName)

        try FileManager.default.createDirectory(at: workDir, withIntermediateDirectories: true)

        var isMounted = false
        var stageDir: URL?
        var keepStageDirOnExit = false

        defer {
            if isMounted {
                detachDiskImage(at: mountPoint)
            }
            if let stageDir, !keepStageDirOnExit {
                try? FileManager.default.removeItem(at: stageDir)
            }
            try? FileManager.default.removeItem(at: workDir)
        }

        // 1. Download SHA-256 and DMG.
        onPhase(.downloading(UpdateDownloadProgress(bytesWritten: 0, totalBytes: nil)))
        let checksumText = try await downloader.downloadText(from: release.checksumURL)
        guard let expectedSHA256 = AppUpdateRelease.parseSHA256(checksumText) else {
            throw AppUpdateInstallError.invalidChecksumFile
        }

        try await downloader.downloadFile(from: release.dmgURL, to: dmgURL) { progress in
            onPhase(.downloading(progress))
        }
        try Task.checkCancellation()

        // 2. Verify SHA-256 before touching or mounting the DMG.
        onPhase(.verifying)
        let actualSHA256 = try Self.sha256Hex(of: dmgURL)
        try Task.checkCancellation()
        guard actualSHA256 == expectedSHA256 else {
            throw AppUpdateInstallError.checksumMismatch(expected: expectedSHA256, actual: actualSHA256)
        }

        // 3. Mount DMG read-only out of sight.
        onPhase(.mounting)
        try Task.checkCancellation()
        try FileManager.default.createDirectory(at: mountPoint, withIntermediateDirectories: true)
        let attachResult = try environment.runCommand(
            "/usr/bin/hdiutil",
            ["attach", "-quiet", "-readonly", "-nobrowse", "-noautoopen", "-mountpoint", mountPoint.path, dmgURL.path]
        )
        guard attachResult.status == 0 else {
            let detail = attachResult.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            throw AppUpdateInstallError.mountFailed(detail)
        }
        isMounted = true

        // 4. Inspect app inside mounted DMG before copying/swapping.
        onPhase(.verifying)
        let mountedAppURL = mountPoint.appending(path: environment.expectedAppName, directoryHint: .isDirectory)
        try validateBundle(at: mountedAppURL, expectedVersion: release.version, newerThan: currentVersion)
        try Task.checkCancellation()

        // 5. Stage copy beside target on the same volume so the swap is atomic.
        onPhase(.installing)
        let parentDir = targetURL.deletingLastPathComponent()
        let createdStage = parentDir.appending(path: ".tally-update-\(UUID().uuidString)", directoryHint: .isDirectory)
        let stageNewDir = createdStage.appending(path: "new", directoryHint: .isDirectory)
        let stageOldDir = createdStage.appending(path: "old", directoryHint: .isDirectory)
        do {
            try FileManager.default.createDirectory(at: stageNewDir, withIntermediateDirectories: true)
            try FileManager.default.createDirectory(at: stageOldDir, withIntermediateDirectories: true)
        } catch {
            throw AppUpdateInstallError.copyFailed(error.localizedDescription)
        }
        stageDir = createdStage

        let targetName = targetURL.lastPathComponent
        let stagedNewApp = stageNewDir.appending(path: targetName, directoryHint: .isDirectory)
        let backupOldApp = stageOldDir.appending(path: targetName, directoryHint: .isDirectory)

        let copyResult = try environment.runCommand("/usr/bin/ditto", [mountedAppURL.path, stagedNewApp.path])
        try Task.checkCancellation()
        guard copyResult.status == 0 else {
            let detail = copyResult.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            throw AppUpdateInstallError.copyFailed(detail)
        }

        // Re-verify the staged copy right before swapping, matching install.sh.
        try validateBundle(at: stagedNewApp, expectedVersion: release.version, newerThan: currentVersion)
        try Task.checkCancellation()

        // Unmount the DMG now that the staged copy is verified.
        detachDiskImage(at: mountPoint)
        isMounted = false

        // Re-check eligibility and flush pending note saves right before replacing the bundle.
        let finalEligibility = environment.checkEligibility(targetURL)
        guard finalEligibility.isEligible else {
            throw AppUpdateInstallError.cannotSelfReplace(finalEligibility)
        }
        guard await beforeSwap() else {
            throw AppUpdateInstallError.unsavedNotes
        }

        // Point of no return: honor any cancel accepted by the UI before the first move,
        // and never cancel once the first move has begun.
        try Task.checkCancellation()

        // 6. Swap target -> old, new -> target; restore old on any failure.
        do {
            try environment.moveItem(targetURL, backupOldApp)
        } catch {
            throw AppUpdateInstallError.swapFailed(reason: error.localizedDescription, restored: true)
        }

        do {
            try environment.moveItem(stagedNewApp, targetURL)
        } catch let swapError {
            do {
                try environment.moveItem(backupOldApp, targetURL)
                throw AppUpdateInstallError.swapFailed(reason: swapError.localizedDescription, restored: true)
            } catch let restoreError as AppUpdateInstallError {
                throw restoreError
            } catch {
                keepStageDirOnExit = true
                throw AppUpdateInstallError.swapFailedRestoreFailed(
                    reason: swapError.localizedDescription,
                    backupPath: backupOldApp.path
                )
            }
        }

        // New bundle is in place; clean up staging and temp work files before relaunching.
        try? FileManager.default.removeItem(at: createdStage)
        stageDir = nil
        try? FileManager.default.removeItem(at: workDir)

        // 7. Schedule relaunch after this process terminates.
        onPhase(.relaunching)
        do {
            try environment.relaunch(targetURL, environment.currentPID())
        } catch {
            throw AppUpdateInstallError.relaunchFailed(error.localizedDescription)
        }
    }

    private func validateBundle(at appURL: URL, expectedVersion: AppVersion, newerThan currentVersion: AppVersion) throws {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: appURL.path),
              let fileType = attributes[.type] as? FileAttributeType,
              fileType == .typeDirectory else {
            throw AppUpdateInstallError.missingAppInImage
        }

        let plistURL = appURL.appending(path: "Contents/Info.plist")
        guard let data = try? Data(contentsOf: plistURL),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else {
            throw AppUpdateInstallError.missingAppInImage
        }

        let bundleID = plist["CFBundleIdentifier"] as? String
        guard bundleID == environment.expectedBundleIdentifier else {
            throw AppUpdateInstallError.unexpectedBundleIdentifier(
                found: bundleID,
                expected: environment.expectedBundleIdentifier
            )
        }

        guard let versionString = plist["CFBundleShortVersionString"] as? String,
              let candidateVersion = AppVersion(versionString) else {
            throw AppUpdateInstallError.invalidBundleVersion
        }
        guard candidateVersion > currentVersion else {
            throw AppUpdateInstallError.bundleVersionNotNewer(
                found: candidateVersion.string,
                current: currentVersion.string
            )
        }
        guard candidateVersion == expectedVersion else {
            throw AppUpdateInstallError.bundleVersionMismatch(
                found: candidateVersion.string,
                expected: expectedVersion.string
            )
        }

        let codesign = try environment.runCommand(
            "/usr/bin/codesign",
            ["--verify", "--deep", "--strict", appURL.path]
        )
        guard codesign.status == 0 else {
            let detail = codesign.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            throw AppUpdateInstallError.invalidCodeSignature(detail)
        }
    }

    private func detachDiskImage(at mountPoint: URL) {
        let first = try? environment.runCommand("/usr/bin/hdiutil", ["detach", "-quiet", mountPoint.path])
        if first?.status != 0 {
            _ = try? environment.runCommand("/usr/bin/hdiutil", ["detach", "-quiet", "-force", mountPoint.path])
        }
    }

    static func sha256Hex(of fileURL: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: fileURL)
        defer { try? handle.close() }
        var hasher = SHA256()
        let chunkSize = 1024 * 1024
        while true {
            let chunk = try handle.read(upToCount: chunkSize) ?? Data()
            if chunk.isEmpty { break }
            hasher.update(data: chunk)
        }
        let digest = hasher.finalize()
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    static func defaultCheckEligibility(for rawAppURL: URL) -> SelfReplaceEligibility {
        let appURL = rawAppURL.standardizedFileURL
        let resolvedPath = appURL.resolvingSymlinksInPath().path

        if appURL.path.contains("/AppTranslocation/") || resolvedPath.contains("/AppTranslocation/") {
            return .translocated
        }

        guard let attributes = try? FileManager.default.attributesOfItem(atPath: appURL.path),
              let fileType = attributes[.type] as? FileAttributeType else {
            return .invalidBundleLocation("Tally’s current app bundle couldn’t be located.")
        }

        if fileType == .typeSymbolicLink {
            return .invalidBundleLocation("Tally is running through a symbolic link and can’t replace itself in place.")
        }

        guard fileType == .typeDirectory, appURL.pathExtension.lowercased() == "app" else {
            return .invalidBundleLocation("Tally isn’t running from a standard application bundle.")
        }

        if let values = try? appURL.resourceValues(forKeys: [.volumeIsReadOnlyKey]),
           values.volumeIsReadOnly == true {
            return .readOnlyVolume
        }

        let parent = appURL.deletingLastPathComponent()
        guard FileManager.default.isWritableFile(atPath: parent.path),
              FileManager.default.isWritableFile(atPath: appURL.path) else {
            return .notWritable(directoryPath: parent.path)
        }

        return .eligible
    }

    static func liveRunCommand(executable: String, arguments: [String]) throws -> CommandResult {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.standardInput = FileHandle.nullDevice

        let outPipe = Pipe()
        let errPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe

        try process.run()

        // Drain both pipes concurrently so large output can never deadlock a pipe buffer.
        final class Buffer: @unchecked Sendable {
            var data = Data()
        }
        let outBuffer = Buffer()
        let errBuffer = Buffer()
        let group = DispatchGroup()

        group.enter()
        DispatchQueue.global(qos: .utility).async {
            outBuffer.data = (try? outPipe.fileHandleForReading.readToEnd()) ?? Data()
            group.leave()
        }
        group.enter()
        DispatchQueue.global(qos: .utility).async {
            errBuffer.data = (try? errPipe.fileHandleForReading.readToEnd()) ?? Data()
            group.leave()
        }

        process.waitUntilExit()
        group.wait()

        return CommandResult(
            status: process.terminationStatus,
            stdout: String(data: outBuffer.data, encoding: .utf8) ?? "",
            stderr: String(data: errBuffer.data, encoding: .utf8) ?? ""
        )
    }

    /// Launches a detached helper that waits for the running process to exit, then opens the replaced bundle.
    static func liveRelaunch(appURL: URL, currentPID: Int32) throws {
        let script = """
        pid="$1"
        app="$2"
        i=0
        while /bin/kill -0 "$pid" 2>/dev/null && [ "$i" -lt 200 ]; do
            /bin/sleep 0.1
            i=$((i + 1))
        done
        /usr/bin/open "$app"
        """
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", script, "tally-relaunch", String(currentPID), appURL.path]
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
    }
}

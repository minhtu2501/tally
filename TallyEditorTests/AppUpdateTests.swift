import Foundation
import XCTest

struct StaticReleaseSource: UpdateReleaseSource {
    let result: Result<AppUpdateRelease, Error>

    func fetchLatestRelease() async throws -> AppUpdateRelease {
        try result.get()
    }
}

final class RecordingReleaseSource: UpdateReleaseSource, @unchecked Sendable {
    private let lock = NSLock()
    private var nextResult: Result<AppUpdateRelease, Error>
    private var callCount = 0

    init(result: Result<AppUpdateRelease, Error>) {
        self.nextResult = result
    }

    var calls: Int { lock.withLock { callCount } }

    func setResult(_ result: Result<AppUpdateRelease, Error>) {
        lock.withLock { nextResult = result }
    }

    func fetchLatestRelease() async throws -> AppUpdateRelease {
        let result = lock.withLock { () -> Result<AppUpdateRelease, Error> in
            callCount += 1
            return nextResult
        }
        return try result.get()
    }
}

final class FakeUpdateClock: @unchecked Sendable {
    private let lock = NSLock()
    private var current: Date

    init(_ iso8601: String) {
        self.current = try! Date(iso8601, strategy: .iso8601)
    }

    var now: Date { lock.withLock { current } }

    func advance(by seconds: TimeInterval) {
        lock.withLock { current = current.addingTimeInterval(seconds) }
    }
}

@MainActor
final class AppUpdateTests: XCTestCase {
    private var suite: String!
    private var defaults: UserDefaults!

    override func setUpWithError() throws {
        suite = "AppUpdateTests-\(UUID().uuidString)"
        defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
    }

    // MARK: - Version comparison

    func testNumericVersionComparisonAndNormalization() throws {
        let v1_9_0 = try XCTUnwrap(AppVersion("1.9.0"))
        let v1_10_0 = try XCTUnwrap(AppVersion("1.10.0"))
        let v1_3 = try XCTUnwrap(AppVersion("1.3"))
        let v1_3_0 = try XCTUnwrap(AppVersion("v1.3.0"))
        let v1_3_1 = try XCTUnwrap(AppVersion("V1.3.1"))
        let v2_0_0 = try XCTUnwrap(AppVersion("2.0.0"))

        XCTAssertLessThan(v1_9_0, v1_10_0, "1.10.0 must compare newer than 1.9.0 numerically")
        XCTAssertGreaterThan(v1_10_0, v1_9_0)
        XCTAssertEqual(v1_3, v1_3_0, "Trailing zero components should compare equal")
        XCTAssertFalse(v1_3 < v1_3_0)
        XCTAssertFalse(v1_3_0 < v1_3)
        XCTAssertLessThan(v1_3_0, v1_3_1)
        XCTAssertLessThan(v1_10_0, v2_0_0)
        XCTAssertEqual(v1_3_0.string, "1.3.0")

        // Reject prerelease suffixes, single integers, or non-numeric strings.
        XCTAssertNil(AppVersion(""))
        XCTAssertNil(AppVersion("1"))
        XCTAssertNil(AppVersion("1.4.0-beta.1"))
        XCTAssertNil(AppVersion("1.4.0-rc1"))
        XCTAssertNil(AppVersion("1.4.x"))
        XCTAssertNil(AppVersion("v1.2.3.4.5"))
    }

    // MARK: - Redirect parsing, constructed asset URLs & privacy request headers

    func testValidRedirectBuildsExpectedReleaseAndAssetURLs() async throws {
        var capturedRequest: URLRequest?
        let source = GitHubReleaseSource { request in
            capturedRequest = request
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 302,
                httpVersion: nil,
                headerFields: ["Location": "https://github.com/minhtu2501/tally/releases/tag/v1.10.0"]
            )!
            return (Data(), response)
        }

        let release = try await source.fetchLatestRelease()
        XCTAssertEqual(capturedRequest?.url?.absoluteString, "https://github.com/minhtu2501/tally/releases/latest")
        XCTAssertEqual(release.version, AppVersion("1.10.0"))
        XCTAssertEqual(release.tagName, "v1.10.0")
        XCTAssertEqual(release.dmgFileName, "Tally-1.10.0.dmg")
        XCTAssertEqual(release.checksumFileName, "Tally-1.10.0.dmg.sha256")
        XCTAssertEqual(release.releasePageURL.absoluteString, "https://github.com/minhtu2501/tally/releases/tag/v1.10.0")
        XCTAssertEqual(
            release.dmgURL.absoluteString,
            "https://github.com/minhtu2501/tally/releases/download/v1.10.0/Tally-1.10.0.dmg"
        )
        XCTAssertEqual(
            release.checksumURL.absoluteString,
            "https://github.com/minhtu2501/tally/releases/download/v1.10.0/Tally-1.10.0.dmg.sha256"
        )
    }

    func testRedirectV1_10_0IsNewerThanV1_9_0EndToEnd() async throws {
        let source = GitHubReleaseSource { request in
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 302,
                httpVersion: nil,
                headerFields: ["Location": "https://github.com/minhtu2501/tally/releases/tag/v1.10.0"]
            )!
            return (Data(), response)
        }
        let controller = makeController(currentVersion: "1.9.0", source: source)

        await controller.checkManually()
        let expected = AppUpdateRelease.githubRelease(version: AppVersion("1.10.0")!)
        XCTAssertEqual(controller.state, .available(expected, eligibility: .eligible, wasSkipped: false))

        let olderSource = GitHubReleaseSource { request in
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 302,
                httpVersion: nil,
                headerFields: ["Location": "https://github.com/minhtu2501/tally/releases/tag/v1.9.0"]
            )!
            return (Data(), response)
        }
        let newerController = makeController(currentVersion: "1.10.0", source: olderSource)
        await newerController.checkManually()
        XCTAssertEqual(newerController.state, .upToDate(version: AppVersion("1.10.0")!, manual: true))
    }

    func testRejectsUntrustedRedirectHostPathSchemeAndNonVersionTags() async {
        // Redirect to another host
        for location in [
            "https://evil.example/minhtu2501/tally/releases/tag/v1.5.0",
            "https://github.com.evil.example/minhtu2501/tally/releases/tag/v1.5.0",
            "https://api.github.com/minhtu2501/tally/releases/tag/v1.5.0",
            "https://github.com:8443/minhtu2501/tally/releases/tag/v1.5.0",
        ] {
            await assertRedirectError(statusCode: 302, location: location, expected: .invalidRedirect)
        }

        // Redirect to another repository or unexpected path
        for location in [
            "https://github.com/otheruser/tally/releases/tag/v1.5.0",
            "https://github.com/minhtu2501/otherrepo/releases/tag/v1.5.0",
            "https://github.com/MINHTU2501/tally/releases/tag/v1.5.0",
            "https://github.com/minhtu2501/tally/releases/tag/v1.5.0/extra",
            "https://github.com/minhtu2501/tally/releases/tag/v1.5.0/",
            "https://github.com/minhtu2501/tally/releases/tag/v1.5.0?foo=bar",
            "https://github.com/minhtu2501/tally/releases/tag/v1.5.0#notes",
            "https://github.com/minhtu2501/tally/releases/tag/",
            "/minhtu2501/tally/releases/tag/v1.5.0",
        ] {
            await assertRedirectError(statusCode: 302, location: location, expected: .invalidRedirect)
        }

        // Missing Location header on redirect
        await assertRedirectError(statusCode: 302, location: nil, expected: .invalidRedirect)

        // Plain HTTP redirect
        await assertRedirectError(
            statusCode: 302,
            location: "http://github.com/minhtu2501/tally/releases/tag/v1.5.0",
            expected: .insecureRedirect
        )

        // Non-version tags
        for tag in ["nightly", "latest", "1.5.0", "V1.5.0", "vv1.5.0", "v1.5.0-beta.1", "v1.5.0-rc1", "v1", "v1.2.3.4.5"] {
            await assertRedirectError(
                statusCode: 302,
                location: "https://github.com/minhtu2501/tally/releases/tag/\(tag)",
                expected: .invalidVersion(tag)
            )
        }
    }

    func testBareReleasesRedirectAnd200MeanNoPublishedRelease() async {
        await assertRedirectError(
            statusCode: 302,
            location: "https://github.com/minhtu2501/tally/releases",
            expected: .noPublishedRelease
        )
        await assertRedirectError(
            statusCode: 302,
            location: "https://github.com/minhtu2501/tally/releases/",
            expected: .noPublishedRelease
        )
        await assertRedirectError(statusCode: 200, location: nil, expected: .noPublishedRelease)
    }

    func testGitHubReleaseSourceMapsHTTPStatusesAndNetworkErrors() async {
        await assertRedirectError(statusCode: 404, location: nil, expected: .httpStatus(404))
        await assertRedirectError(statusCode: 429, location: nil, expected: .httpStatus(429))
        await assertRedirectError(statusCode: 503, location: nil, expected: .httpStatus(503))

        let offlineSource = GitHubReleaseSource { _ in
            throw URLError(.notConnectedToInternet)
        }
        do {
            _ = try await offlineSource.fetchLatestRelease()
            XCTFail("Expected offline error")
        } catch let error as AppUpdateCheckError {
            XCTAssertEqual(error, .offline)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }

        let networkSource = GitHubReleaseSource { _ in
            throw URLError(.cannotDecodeRawData)
        }
        do {
            _ = try await networkSource.fetchLatestRelease()
            XCTFail("Expected network error")
        } catch let error as AppUpdateCheckError {
            if case .network(let message) = error {
                XCTAssertFalse(message.isEmpty)
            } else {
                XCTFail("Expected network error, got \(error)")
            }
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testParseSHA256Formats() {
        let validHex = String(repeating: "a1b2c3d4", count: 8)
        XCTAssertEqual(AppUpdateRelease.parseSHA256("\(validHex)  Tally-1.4.0.dmg\n"), validHex)
        XCTAssertEqual(AppUpdateRelease.parseSHA256("\n  \(validHex.uppercased())\tTally-1.4.0.dmg  "), validHex)
        XCTAssertNil(AppUpdateRelease.parseSHA256("not-a-hash  Tally-1.4.0.dmg"))
        XCTAssertNil(AppUpdateRelease.parseSHA256("abcd1234  Tally-1.4.0.dmg"))
        XCTAssertNil(AppUpdateRelease.parseSHA256(""))
    }

    func testGitHubRequestUsesPlainGETAndNoIdentifyingOrAPIHeaders() {
        let request = GitHubReleaseSource.makeRequest()
        XCTAssertEqual(request.url?.absoluteString, "https://github.com/minhtu2501/tally/releases/latest")
        XCTAssertEqual(request.httpMethod, "GET")
        XCTAssertFalse(request.httpShouldHandleCookies)
        XCTAssertEqual(request.value(forHTTPHeaderField: "User-Agent"), AppUpdateConfiguration.userAgent)
        XCTAssertEqual(request.value(forHTTPHeaderField: "Accept-Language"), "en")
        XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
        XCTAssertNil(request.value(forHTTPHeaderField: "Cookie"))
        XCTAssertNil(request.value(forHTTPHeaderField: "Accept"))
        XCTAssertNil(request.value(forHTTPHeaderField: "X-GitHub-Api-Version"))
    }

    func testLiveDownloadClientReportsMissingAssetAndRefusesInsecureRedirect() async throws {
        let release = AppUpdateRelease.githubRelease(version: AppVersion("1.4.0")!)

        // Missing .sha256 asset (404)
        let checksumClient = makeStubDownloadClient { request in
            let response = HTTPURLResponse(url: request.url!, statusCode: 404, httpVersion: nil, headerFields: nil)!
            return (response, Data())
        }
        do {
            _ = try await checksumClient.downloadText(from: release.checksumURL)
            XCTFail("Expected missingAsset for 404 checksum")
        } catch let error as AppUpdateInstallError {
            XCTAssertEqual(error, .missingAsset(fileName: "Tally-1.4.0.dmg.sha256"))
            XCTAssertTrue(error.localizedDescription.contains("Tally-1.4.0.dmg.sha256"))
        }

        // Missing .dmg asset (404)
        let tempFile = FileManager.default.temporaryDirectory.appending(path: "missing-dmg-\(UUID().uuidString).dmg")
        defer { try? FileManager.default.removeItem(at: tempFile) }
        let dmgClient = makeStubDownloadClient { request in
            let response = HTTPURLResponse(url: request.url!, statusCode: 404, httpVersion: nil, headerFields: nil)!
            return (response, Data())
        }
        do {
            try await dmgClient.downloadFile(from: release.dmgURL, to: tempFile) { _ in }
            XCTFail("Expected missingAsset for 404 DMG")
        } catch let error as AppUpdateInstallError {
            XCTAssertEqual(error, .missingAsset(fileName: "Tally-1.4.0.dmg"))
            XCTAssertTrue(error.localizedDescription.contains("Tally-1.4.0.dmg"))
        }

        // Refuses HTTP redirect downgrade on both text and file download
        let insecureClient = makeStubDownloadClient { request in
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 302,
                httpVersion: nil,
                headerFields: ["Location": "http://objects.example/Tally-1.4.0.dmg"]
            )!
            return (response, Data())
        }
        do {
            _ = try await insecureClient.downloadText(from: release.checksumURL)
            XCTFail("Expected insecureRedirect on text download")
        } catch let error as AppUpdateInstallError {
            XCTAssertEqual(error, .insecureRedirect)
        }

        do {
            try await insecureClient.downloadFile(from: release.dmgURL, to: tempFile) { _ in }
            XCTFail("Expected insecureRedirect on file download")
        } catch let error as AppUpdateInstallError {
            XCTAssertEqual(error, .insecureRedirect)
        }
    }

    // MARK: - No downgrade, skipped versions, throttle, silent vs manual errors

    func testNeverOffersDowngradeOrSameVersion() async throws {
        let source = RecordingReleaseSource(result: .success(makeRelease("1.2.0")))
        let controller = makeController(currentVersion: "1.3.0", source: source)

        await controller.checkManually()
        XCTAssertEqual(controller.state, .upToDate(version: AppVersion("1.3.0")!, manual: true))
        XCTAssertFalse(controller.showsToolbarIndicator)

        source.setResult(.success(makeRelease("1.3.0")))
        await controller.checkManually()
        XCTAssertEqual(controller.state, .upToDate(version: AppVersion("1.3.0")!, manual: true))
        XCTAssertFalse(controller.showsToolbarIndicator)
    }

    func testSkippedVersionStaysHiddenOnAutomaticCheckButShowsOnManualCheck() async {
        let release14 = makeRelease("1.4.0")
        let source = RecordingReleaseSource(result: .success(release14))
        let clock = FakeUpdateClock("2026-12-19T10:00:00Z")
        let controller = makeController(currentVersion: "1.3.0", source: source, clock: clock)

        // Automatic check finds 1.4.0.
        await controller.checkAutomaticallyIfDue()
        XCTAssertEqual(controller.state, .available(release14, eligibility: .eligible, wasSkipped: false))
        XCTAssertTrue(controller.showsToolbarIndicator)

        // User skips 1.4.0.
        controller.skipAvailableUpdate()
        XCTAssertEqual(controller.state, .idle)
        XCTAssertEqual(controller.preferences.skippedUpdateVersion, "1.4.0")
        XCTAssertFalse(controller.showsToolbarIndicator)

        // Next day: automatic check sees 1.4.0 again -> stays hidden.
        clock.advance(by: 25 * 60 * 60)
        await controller.checkAutomaticallyIfDue()
        XCTAssertEqual(controller.state, .idle)
        XCTAssertFalse(controller.showsToolbarIndicator)

        // Manual check shows 1.4.0 even though it was skipped.
        await controller.checkManually()
        XCTAssertEqual(controller.state, .available(release14, eligibility: .eligible, wasSkipped: true))
        XCTAssertFalse(controller.showsToolbarIndicator, "Skipped version should remain quiet in the toolbar unless unskipped")

        // When 1.5.0 ships, automatic check notifies again.
        let release15 = makeRelease("1.5.0")
        source.setResult(.success(release15))
        clock.advance(by: 25 * 60 * 60)
        await controller.checkAutomaticallyIfDue()
        XCTAssertEqual(controller.state, .available(release15, eligibility: .eligible, wasSkipped: false))
        XCTAssertTrue(controller.showsToolbarIndicator)
    }

    func testTwentyFourHourThrottleAndToggle() async {
        let source = RecordingReleaseSource(result: .success(makeRelease("1.3.0")))
        let clock = FakeUpdateClock("2026-12-19T10:00:00Z")
        let controller = makeController(currentVersion: "1.3.0", source: source, clock: clock)

        XCTAssertTrue(controller.automaticallyChecks, "Automatic checks default to on")

        // First check runs immediately.
        let first = await controller.checkAutomaticallyIfDue()
        XCTAssertTrue(first)
        XCTAssertEqual(source.calls, 1)

        // 23h 59m later: throttled.
        clock.advance(by: 24 * 60 * 60 - 60)
        let withinWindow = await controller.checkAutomaticallyIfDue()
        XCTAssertFalse(withinWindow)
        XCTAssertEqual(source.calls, 1)

        // 2 minutes later (24h 01m total): runs again.
        clock.advance(by: 120)
        let afterWindow = await controller.checkAutomaticallyIfDue()
        XCTAssertTrue(afterWindow)
        XCTAssertEqual(source.calls, 2)

        // Turning off automatic checks suppresses scheduled checks, but manual checks still run.
        controller.automaticallyChecks = false
        clock.advance(by: 48 * 60 * 60)
        let disabledCheck = await controller.checkAutomaticallyIfDue()
        XCTAssertFalse(disabledCheck)
        XCTAssertEqual(source.calls, 2)

        await controller.checkManually()
        XCTAssertEqual(source.calls, 3)
    }

    func testAutomaticFailureStaysSilentWhileManualFailureReportsReason() async {
        let source = RecordingReleaseSource(result: .failure(AppUpdateCheckError.offline))
        let clock = FakeUpdateClock("2026-12-19T10:00:00Z")
        let controller = makeController(currentVersion: "1.3.0", source: source, clock: clock)

        await controller.checkAutomaticallyIfDue()
        XCTAssertEqual(controller.state, .idle, "Automatic check failure must stay silent")
        XCTAssertFalse(controller.showsToolbarIndicator)

        source.setResult(.failure(AppUpdateCheckError.noPublishedRelease))
        await controller.checkManually()
        XCTAssertEqual(controller.state, .checkFailed(message: AppUpdateCheckError.noPublishedRelease.localizedDescription))
        XCTAssertFalse(controller.showsToolbarIndicator)

        source.setResult(.failure(AppUpdateCheckError.httpStatus(429)))
        await controller.checkManually()
        XCTAssertEqual(controller.state, .checkFailed(message: AppUpdateCheckError.httpStatus(429).localizedDescription))
        XCTAssertFalse(controller.showsToolbarIndicator)
    }

    func testCannotSelfReplaceOffersReleasePageInsteadOfSwapping() async {
        let release = makeRelease("1.4.0")
        let source = RecordingReleaseSource(result: .success(release))
        var openedURLs: [URL] = []
        let controller = makeController(
            currentVersion: "1.3.0",
            source: source,
            eligibility: .readOnlyVolume,
            openURL: { openedURLs.append($0) }
        )

        await controller.checkManually()
        XCTAssertEqual(controller.state, .available(release, eligibility: .readOnlyVolume, wasSkipped: false))

        let installed = await controller.installAvailableUpdate()
        XCTAssertFalse(installed, "Must refuse to self-replace on read-only volume")
        XCTAssertEqual(controller.state, .available(release, eligibility: .readOnlyVolume, wasSkipped: false))

        controller.openReleaseNotes()
        XCTAssertEqual(openedURLs, [release.releasePageURL])
    }

    func testEligibilityDetectsTranslocatedAndNonWritableLocations() throws {
        let translocatedURL = URL(fileURLWithPath: "/private/var/folders/ab/cd/T/AppTranslocation/1234/d/Tally.app")
        XCTAssertEqual(AppUpdateInstaller.defaultCheckEligibility(for: translocatedURL), .translocated)

        let tempDir = FileManager.default.temporaryDirectory.appending(path: "EligibilityTest-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: tempDir.path)
            try? FileManager.default.removeItem(at: tempDir)
        }

        let appURL = tempDir.appending(path: "Tally.app", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: appURL, withIntermediateDirectories: true)
        XCTAssertEqual(AppUpdateInstaller.defaultCheckEligibility(for: appURL), .eligible)

        // Symlink bundle is rejected.
        let linkURL = tempDir.appending(path: "LinkedTally.app")
        try FileManager.default.createSymbolicLink(at: linkURL, withDestinationURL: appURL)
        if case .invalidBundleLocation = AppUpdateInstaller.defaultCheckEligibility(for: linkURL) {
            // expected
        } else {
            XCTFail("Symlinked bundle should not be eligible")
        }

        // Non-writable parent directory is rejected without asking for admin credentials.
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: tempDir.path)
        if geteuid() != 0 {
            XCTAssertEqual(AppUpdateInstaller.defaultCheckEligibility(for: appURL), .notWritable(directoryPath: tempDir.path))
        }
    }

    func testKeepUpdatesCurrentChecksAtLaunchAndAfterWakeOnlyWhenDue() async throws {
        let release = makeRelease("1.4.0")
        let source = RecordingReleaseSource(result: .success(release))
        let clock = FakeUpdateClock("2026-12-19T10:00:00Z")
        let wakes = NotificationCenter()
        let controller = makeController(currentVersion: "1.3.0", source: source, clock: clock)
        defer { controller.stopScheduling() }

        controller.keepUpdatesCurrent(every: .seconds(3600), afterWake: .zero, notifications: wakes)
        try await waitForCondition("initial launch check") { source.calls == 1 }
        XCTAssertEqual(controller.state, .available(release, eligibility: .eligible, wasSkipped: false))

        // Wake 1 hour later: throttled by 24h window.
        clock.advance(by: 60 * 60)
        wakes.post(name: NSWorkspace.didWakeNotification, object: nil)
        try await Task.sleep(for: .milliseconds(50))
        XCTAssertEqual(source.calls, 1)

        // Wake 24 hours later: triggers a new check.
        clock.advance(by: 24 * 60 * 60)
        wakes.post(name: NSWorkspace.didWakeNotification, object: nil)
        try await waitForCondition("post-wake check after 24h") { source.calls == 2 }
    }

    func testCancelInstallRestoresAvailableStateAndCleansUp() async throws {
        struct HangingDownloadClient: UpdateDownloadClient {
            let started: @Sendable () -> Void

            func downloadText(from url: URL) async throws -> String {
                String(repeating: "a", count: 64) + "  Tally-1.4.0.dmg\n"
            }

            func downloadFile(
                from url: URL,
                to destination: URL,
                onProgress: @escaping @Sendable (UpdateDownloadProgress) -> Void
            ) async throws {
                onProgress(UpdateDownloadProgress(bytesWritten: 25, totalBytes: 100))
                started()
                try await Task.sleep(for: .seconds(30))
            }
        }

        let tempRoot = FileManager.default.temporaryDirectory
            .appending(path: "CancelInstallTest-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let release = makeRelease("1.4.0")
        let downloadStarted = XCTestExpectation(description: "download started")
        let prefs = TallyPreferences(defaults: defaults)
        let env = UpdateInstallEnvironment(
            runningAppURL: { URL(fileURLWithPath: "/tmp/CancelTestTally.app") },
            currentVersion: { AppVersion("1.3.0")! },
            expectedBundleIdentifier: AppUpdateConfiguration.expectedBundleIdentifier,
            expectedAppName: AppUpdateConfiguration.expectedAppName,
            temporaryRoot: { tempRoot },
            checkEligibility: { _ in .eligible },
            moveItem: { _, _ in },
            runCommand: { _, _ in CommandResult(status: 0, stdout: "", stderr: "") },
            relaunch: { _, _ in },
            currentPID: { 42 }
        )
        let controller = AppUpdateController(
            preferences: prefs,
            currentVersion: AppVersion("1.3.0"),
            releaseSource: StaticReleaseSource(result: .success(release)),
            installer: AppUpdateInstaller(
                downloader: HangingDownloadClient { downloadStarted.fulfill() },
                environment: env
            ),
            terminate: {},
            openURL: { _ in }
        )

        await controller.checkManually()
        let installTask = Task { await controller.installAvailableUpdate() }
        await fulfillment(of: [downloadStarted], timeout: 2)
        XCTAssertTrue(controller.canCancelInstall)

        controller.cancelInstall()
        let succeeded = await installTask.value
        XCTAssertFalse(succeeded)
        XCTAssertEqual(controller.state, .available(release, eligibility: .eligible, wasSkipped: false))
        let remaining = try FileManager.default.contentsOfDirectory(atPath: tempRoot.path)
        XCTAssertTrue(remaining.isEmpty, "Cancelled install must clean up temporary work directory")
    }

    private func waitForCondition(_ label: String, timeout: TimeInterval = 2, condition: @escaping @MainActor () -> Bool) async throws {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition() {
            if Date() >= deadline {
                XCTFail("Timed out waiting for \(label)")
                return
            }
            try await Task.sleep(for: .milliseconds(10))
        }
    }

    // MARK: - Helpers

    private func makeController(
        currentVersion: String,
        source: any UpdateReleaseSource,
        clock: FakeUpdateClock = FakeUpdateClock("2026-12-19T10:00:00Z"),
        eligibility: SelfReplaceEligibility = .eligible,
        openURL: @escaping @MainActor (URL) -> Void = { _ in }
    ) -> AppUpdateController {
        let prefs = TallyPreferences(defaults: defaults)
        let version = AppVersion(currentVersion)!
        let env = UpdateInstallEnvironment(
            runningAppURL: { URL(fileURLWithPath: "/tmp/TestTally.app") },
            currentVersion: { version },
            expectedBundleIdentifier: AppUpdateConfiguration.expectedBundleIdentifier,
            expectedAppName: AppUpdateConfiguration.expectedAppName,
            temporaryRoot: { FileManager.default.temporaryDirectory },
            checkEligibility: { _ in eligibility },
            moveItem: { _, _ in },
            runCommand: { _, _ in CommandResult(status: 0, stdout: "", stderr: "") },
            relaunch: { _, _ in },
            currentPID: { 42 }
        )
        return AppUpdateController(
            preferences: prefs,
            currentVersion: version,
            releaseSource: source,
            installer: AppUpdateInstaller(environment: env),
            now: { clock.now },
            terminate: {},
            openURL: openURL
        )
    }

    private func makeRelease(_ version: String) -> AppUpdateRelease {
        AppUpdateRelease.githubRelease(version: AppVersion(version)!)
    }

    private func assertRedirectError(
        statusCode: Int,
        location: String?,
        expected: AppUpdateCheckError,
        file: StaticString = #filePath,
        line: UInt = #line
    ) async {
        let source = GitHubReleaseSource { request in
            let headers = location.map { ["Location": $0] }
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: statusCode,
                httpVersion: nil,
                headerFields: headers
            )!
            return (Data(), response)
        }
        do {
            _ = try await source.fetchLatestRelease()
            XCTFail("Expected \(expected) for status \(statusCode), location \(String(describing: location))", file: file, line: line)
        } catch let error as AppUpdateCheckError {
            XCTAssertEqual(error, expected, "Mismatch for status \(statusCode), location \(String(describing: location))", file: file, line: line)
        } catch {
            XCTFail("Unexpected error \(error) for status \(statusCode), location \(String(describing: location))", file: file, line: line)
        }
    }

    private func makeStubDownloadClient(
        handler: @escaping @Sendable (URLRequest) throws -> (HTTPURLResponse, Data)
    ) -> LiveUpdateDownloadClient {
        StubUpdateURLProtocol.setHandler(handler)
        return LiveUpdateDownloadClient {
            let configuration = URLSessionConfiguration.ephemeral
            configuration.protocolClasses = [StubUpdateURLProtocol.self]
            return configuration
        }
    }
}

private final class StubUpdateURLProtocol: URLProtocol, @unchecked Sendable {
    private static let lock = NSLock()
    private static var handler: (@Sendable (URLRequest) throws -> (HTTPURLResponse, Data))?

    static func setHandler(_ newHandler: @escaping @Sendable (URLRequest) throws -> (HTTPURLResponse, Data)) {
        lock.withLock { handler = newHandler }
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let handler = Self.lock.withLock({ Self.handler }) else {
            client?.urlProtocol(self, didFailWithError: URLError(.unknown))
            return
        }
        do {
            let (response, data) = try handler(request)
            if (300..<400).contains(response.statusCode),
               let location = response.value(forHTTPHeaderField: "Location"),
               let redirectURL = URL(string: location) {
                var redirectRequest = URLRequest(url: redirectURL)
                redirectRequest.httpMethod = request.httpMethod
                client?.urlProtocol(self, wasRedirectedTo: redirectRequest, redirectResponse: response)
                client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
                client?.urlProtocolDidFinishLoading(self)
                return
            }
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            if !data.isEmpty {
                client?.urlProtocol(self, didLoad: data)
            }
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}

import Foundation
import XCTest

private struct LocalFileDownloadClient: UpdateDownloadClient {
    let dmgFile: URL
    let checksumContent: String

    func downloadText(from url: URL) async throws -> String {
        checksumContent
    }

    func downloadFile(
        from url: URL,
        to destination: URL,
        onProgress: @escaping @Sendable (UpdateDownloadProgress) -> Void
    ) async throws {
        let attrs = try FileManager.default.attributesOfItem(atPath: dmgFile.path)
        let size = (attrs[.size] as? NSNumber)?.int64Value ?? 100
        onProgress(UpdateDownloadProgress(bytesWritten: size / 2, totalBytes: size))
        try FileManager.default.copyItem(at: dmgFile, to: destination)
        onProgress(UpdateDownloadProgress(bytesWritten: size, totalBytes: size))
    }
}

/// Full end-to-end tests of the DMG download, SHA-256 verification, read-only mount, bundle inspection,
/// ad-hoc codesign verification, atomic swap with rollback, cleanup, and relaunch scheduling using
/// locally built fixture DMGs in a temporary directory. Never touches the network or `/Applications`.
@MainActor
final class AppUpdateInstallIntegrationTests: XCTestCase {
    private var root: URL!
    private var appsDir: URL!
    private var tempRoot: URL!
    private var installedApp: URL!
    private var suite: String!
    private var defaults: UserDefaults!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory
            .appending(path: "TallyUpdateIntegration-\(UUID().uuidString)", directoryHint: .isDirectory)
        appsDir = root.appending(path: "Applications", directoryHint: .isDirectory)
        tempRoot = root.appending(path: "Temp", directoryHint: .isDirectory)
        installedApp = appsDir.appending(path: "Tally.app", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: appsDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)

        suite = "AppUpdateInstallIntegration-\(UUID().uuidString)"
        defaults = try XCTUnwrap(UserDefaults(suiteName: suite))

        try buildSignedAppBundle(
            at: installedApp,
            bundleID: AppUpdateConfiguration.expectedBundleIdentifier,
            version: "1.3.0",
            marker: "old-1.3.0"
        )
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: root)
        defaults.removePersistentDomain(forName: suite)
    }

    func testFullInstallFlowReplacesBundleCleansUpAndSchedulesRelaunch() async throws {
        let (dmgURL, sha256) = try buildFixtureDMG(
            name: "Tally-1.4.0.dmg",
            bundleID: AppUpdateConfiguration.expectedBundleIdentifier,
            version: "1.4.0",
            marker: "new-1.4.0",
            adHocSign: true,
            format: "UDZO"
        )

        let relaunched = LockedBox<[(URL, Int32)]>([])
        var terminateCount = 0

        let env = makeEnvironment(
            currentVersion: "1.3.0",
            relaunch: { url, pid in relaunched.modify { $0.append((url, pid)) } }
        )
        let installer = AppUpdateInstaller(
            downloader: LocalFileDownloadClient(dmgFile: dmgURL, checksumContent: "\(sha256)  Tally-1.4.0.dmg\n"),
            environment: env
        )
        let release = makeRelease("1.4.0")
        let prefs = TallyPreferences(defaults: defaults)
        prefs.skippedUpdateVersion = "1.4.0"

        let controller = AppUpdateController(
            preferences: prefs,
            currentVersion: AppVersion("1.3.0"),
            releaseSource: StaticReleaseSource(result: .success(release)),
            installer: installer,
            terminate: { terminateCount += 1 },
            openURL: { _ in }
        )

        await controller.checkManually()
        XCTAssertEqual(controller.state, .available(release, eligibility: .eligible, wasSkipped: true))

        let succeeded = await controller.installAvailableUpdate()
        XCTAssertTrue(succeeded, "Expected fixture DMG install to succeed; state=\(controller.state)")
        XCTAssertEqual(terminateCount, 1)
        XCTAssertEqual(relaunched.value.count, 1)
        XCTAssertEqual(relaunched.value.first?.0.standardizedFileURL, installedApp.standardizedFileURL)
        XCTAssertNil(prefs.skippedUpdateVersion, "Installing clears skipped version")

        // Verify installed bundle was replaced with 1.4.0 and passes strict codesign.
        XCTAssertEqual(try readBundleVersion(at: installedApp), "1.4.0")
        XCTAssertEqual(try readMarker(at: installedApp), "new-1.4.0")
        let verify = try AppUpdateInstaller.liveRunCommand(
            executable: "/usr/bin/codesign",
            arguments: ["--verify", "--deep", "--strict", installedApp.path]
        )
        XCTAssertEqual(verify.status, 0, "Installed bundle must pass strict codesign: \(verify.stderr)")

        // Verify all temp files and staging directories were cleaned up.
        try assertNoLeftoverTempOrStagingFiles()
    }

    func testMissingAssetAtDownloadLeavesRunningAppUntouchedAndReportsClearMessage() async throws {
        struct MissingAssetDownloadClient: UpdateDownloadClient {
            let missingChecksum: Bool
            let validChecksum: String

            func downloadText(from url: URL) async throws -> String {
                if missingChecksum {
                    throw AppUpdateInstallError.missingAsset(fileName: url.lastPathComponent)
                }
                return validChecksum
            }

            func downloadFile(
                from url: URL,
                to destination: URL,
                onProgress: @escaping @Sendable (UpdateDownloadProgress) -> Void
            ) async throws {
                throw AppUpdateInstallError.missingAsset(fileName: url.lastPathComponent)
            }
        }

        let release = makeRelease("1.4.0")
        let prefs = TallyPreferences(defaults: defaults)
        let validHash = String(repeating: "a", count: 64) + "  Tally-1.4.0.dmg\n"

        // Case 1: missing .sha256 asset
        let missingChecksumController = AppUpdateController(
            preferences: prefs,
            currentVersion: AppVersion("1.3.0"),
            releaseSource: StaticReleaseSource(result: .success(release)),
            installer: AppUpdateInstaller(
                downloader: MissingAssetDownloadClient(missingChecksum: true, validChecksum: validHash),
                environment: makeEnvironment(currentVersion: "1.3.0")
            ),
            terminate: {},
            openURL: { _ in }
        )
        await missingChecksumController.checkManually()
        let checksumInstalled = await missingChecksumController.installAvailableUpdate()
        XCTAssertFalse(checksumInstalled)
        XCTAssertEqual(
            missingChecksumController.state,
            .installFailed(
                release,
                message: AppUpdateInstallError.missingAsset(fileName: "Tally-1.4.0.dmg.sha256").localizedDescription
            )
        )
        XCTAssertEqual(try readBundleVersion(at: installedApp), "1.3.0")
        XCTAssertEqual(try readMarker(at: installedApp), "old-1.3.0")
        try assertNoLeftoverTempOrStagingFiles()

        // Case 2: missing .dmg asset
        let missingDMGController = AppUpdateController(
            preferences: prefs,
            currentVersion: AppVersion("1.3.0"),
            releaseSource: StaticReleaseSource(result: .success(release)),
            installer: AppUpdateInstaller(
                downloader: MissingAssetDownloadClient(missingChecksum: false, validChecksum: validHash),
                environment: makeEnvironment(currentVersion: "1.3.0")
            ),
            terminate: {},
            openURL: { _ in }
        )
        await missingDMGController.checkManually()
        let dmgInstalled = await missingDMGController.installAvailableUpdate()
        XCTAssertFalse(dmgInstalled)
        XCTAssertEqual(
            missingDMGController.state,
            .installFailed(
                release,
                message: AppUpdateInstallError.missingAsset(fileName: "Tally-1.4.0.dmg").localizedDescription
            )
        )
        XCTAssertEqual(try readBundleVersion(at: installedApp), "1.3.0")
        XCTAssertEqual(try readMarker(at: installedApp), "old-1.3.0")
        try assertNoLeftoverTempOrStagingFiles()
    }

    func testChecksumMismatchRejectsBeforeMountingAndLeavesBundleUntouched() async throws {
        let (dmgURL, _) = try buildFixtureDMG(
            name: "Tally-1.4.0.dmg",
            bundleID: AppUpdateConfiguration.expectedBundleIdentifier,
            version: "1.4.0",
            marker: "new-1.4.0",
            adHocSign: true
        )
        let wrongHash = String(repeating: "0", count: 64)
        let commands = LockedBox<[String]>([])
        let env = makeEnvironment(
            currentVersion: "1.3.0",
            runCommand: { exe, args in
                commands.modify { $0.append(exe) }
                return try AppUpdateInstaller.liveRunCommand(executable: exe, arguments: args)
            }
        )
        let installer = AppUpdateInstaller(
            downloader: LocalFileDownloadClient(dmgFile: dmgURL, checksumContent: "\(wrongHash)  Tally-1.4.0.dmg\n"),
            environment: env
        )

        do {
            try await installer.install(release: makeRelease("1.4.0"), onPhase: { _ in })
            XCTFail("Expected checksumMismatch")
        } catch let error as AppUpdateInstallError {
            if case .checksumMismatch = error {
                // expected
            } else {
                XCTFail("Unexpected error: \(error)")
            }
        }

        XCTAssertFalse(commands.value.contains("/usr/bin/hdiutil"), "Must never mount a DMG whose SHA-256 failed")
        XCTAssertEqual(try readBundleVersion(at: installedApp), "1.3.0")
        XCTAssertEqual(try readMarker(at: installedApp), "old-1.3.0")
        try assertNoLeftoverTempOrStagingFiles()
    }

    func testWrongBundleIdentifierInsideDMGIsRejectedAndCleanedUp() async throws {
        let (dmgURL, sha256) = try buildFixtureDMG(
            name: "Tally-1.4.0.dmg",
            bundleID: "com.example.imposter",
            version: "1.4.0",
            marker: "bad-id",
            adHocSign: true
        )
        let installer = AppUpdateInstaller(
            downloader: LocalFileDownloadClient(dmgFile: dmgURL, checksumContent: "\(sha256)  Tally-1.4.0.dmg\n"),
            environment: makeEnvironment(currentVersion: "1.3.0")
        )

        do {
            try await installer.install(release: makeRelease("1.4.0"), onPhase: { _ in })
            XCTFail("Expected unexpectedBundleIdentifier")
        } catch let error as AppUpdateInstallError {
            XCTAssertEqual(
                error,
                .unexpectedBundleIdentifier(
                    found: "com.example.imposter",
                    expected: AppUpdateConfiguration.expectedBundleIdentifier
                )
            )
        }

        XCTAssertEqual(try readBundleVersion(at: installedApp), "1.3.0")
        XCTAssertEqual(try readMarker(at: installedApp), "old-1.3.0")
        try assertNoLeftoverTempOrStagingFiles()
    }

    func testOlderOrEqualVersionInsideDMGIsRejected() async throws {
        let (dmgURL, sha256) = try buildFixtureDMG(
            name: "Tally-1.4.0.dmg",
            bundleID: AppUpdateConfiguration.expectedBundleIdentifier,
            version: "1.2.9",
            marker: "older-inside",
            adHocSign: true
        )
        let installer = AppUpdateInstaller(
            downloader: LocalFileDownloadClient(dmgFile: dmgURL, checksumContent: "\(sha256)  Tally-1.4.0.dmg\n"),
            environment: makeEnvironment(currentVersion: "1.3.0")
        )

        do {
            try await installer.install(release: makeRelease("1.4.0"), onPhase: { _ in })
            XCTFail("Expected bundleVersionNotNewer")
        } catch let error as AppUpdateInstallError {
            XCTAssertEqual(error, .bundleVersionNotNewer(found: "1.2.9", current: "1.3.0"))
        }

        XCTAssertEqual(try readBundleVersion(at: installedApp), "1.3.0")
        try assertNoLeftoverTempOrStagingFiles()
    }

    func testUnsignedBundleInsideDMGFailsCodesignVerification() async throws {
        let (dmgURL, sha256) = try buildFixtureDMG(
            name: "Tally-1.4.0.dmg",
            bundleID: AppUpdateConfiguration.expectedBundleIdentifier,
            version: "1.4.0",
            marker: "tampered",
            adHocSign: false
        )
        let installer = AppUpdateInstaller(
            downloader: LocalFileDownloadClient(dmgFile: dmgURL, checksumContent: "\(sha256)  Tally-1.4.0.dmg\n"),
            environment: makeEnvironment(currentVersion: "1.3.0")
        )

        do {
            try await installer.install(release: makeRelease("1.4.0"), onPhase: { _ in })
            XCTFail("Expected invalidCodeSignature")
        } catch let error as AppUpdateInstallError {
            if case .invalidCodeSignature = error {
                // expected
            } else {
                XCTFail("Expected invalidCodeSignature, got \(error)")
            }
        }

        XCTAssertEqual(try readBundleVersion(at: installedApp), "1.3.0")
        try assertNoLeftoverTempOrStagingFiles()
    }

    func testFailedSwapRestoresPreviousBundleAndCleansUp() async throws {
        let (dmgURL, sha256) = try buildFixtureDMG(
            name: "Tally-1.4.0.dmg",
            bundleID: AppUpdateConfiguration.expectedBundleIdentifier,
            version: "1.4.0",
            marker: "new-1.4.0",
            adHocSign: true,
            format: "UDZO"
        )
        let moveCount = LockedBox<Int>(0)
        let relaunched = LockedBox<Bool>(false)

        let env = makeEnvironment(
            currentVersion: "1.3.0",
            moveItem: { source, destination in
                let step = moveCount.modify { current -> Int in
                    current += 1
                    return current
                }
                // Step 1 moves old target -> stage/old. Fail step 2 (stage/new -> target).
                // Step 3 restores stage/old -> target.
                if step == 2 {
                    throw NSError(domain: NSPOSIXErrorDomain, code: Int(EIO), userInfo: [
                        NSLocalizedDescriptionKey: "Simulated swap failure",
                    ])
                }
                try FileManager.default.moveItem(at: source, to: destination)
            },
            relaunch: { _, _ in relaunched.modify { $0 = true } }
        )

        let installer = AppUpdateInstaller(
            downloader: LocalFileDownloadClient(dmgFile: dmgURL, checksumContent: "\(sha256)  Tally-1.4.0.dmg\n"),
            environment: env
        )

        do {
            try await installer.install(release: makeRelease("1.4.0"), onPhase: { _ in })
            XCTFail("Expected swapFailed")
        } catch let error as AppUpdateInstallError {
            if case .swapFailed(_, let restored) = error {
                XCTAssertTrue(restored, "Old bundle must be restored after failed swap")
            } else {
                XCTFail("Unexpected error: \(error)")
            }
        }

        XCTAssertEqual(moveCount.value, 3, "Expected move-to-old, failed move-new-in, and restore-from-old")
        XCTAssertFalse(relaunched.value, "Must not relaunch after a failed swap")
        XCTAssertEqual(try readBundleVersion(at: installedApp), "1.3.0", "Original 1.3.0 bundle must be back in place")
        XCTAssertEqual(try readMarker(at: installedApp), "old-1.3.0")
        try assertNoLeftoverTempOrStagingFiles()
    }

    func testRunningFromMountedReadOnlyDMGIsDetectedAsReadOnlyVolume() async throws {
        let (dmgURL, _) = try buildFixtureDMG(
            name: "Tally-1.4.0.dmg",
            bundleID: AppUpdateConfiguration.expectedBundleIdentifier,
            version: "1.4.0",
            marker: "readonly-test",
            adHocSign: true,
            format: "UDZO"
        )
        let mountPoint = root.appending(path: "ReadOnlyMount", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: mountPoint, withIntermediateDirectories: true)

        let attach = try AppUpdateInstaller.liveRunCommand(
            executable: "/usr/bin/hdiutil",
            arguments: ["attach", "-quiet", "-readonly", "-nobrowse", "-noautoopen", "-mountpoint", mountPoint.path, dmgURL.path]
        )
        XCTAssertEqual(attach.status, 0, "Failed to mount test DMG: \(attach.stderr)")
        defer {
            _ = try? AppUpdateInstaller.liveRunCommand(executable: "/usr/bin/hdiutil", arguments: ["detach", "-quiet", mountPoint.path])
        }

        let mountedApp = mountPoint.appending(path: "Tally.app", directoryHint: .isDirectory)
        XCTAssertEqual(AppUpdateInstaller.defaultCheckEligibility(for: mountedApp), .readOnlyVolume)
    }

    func testUnsavedNotesAbortBeforeSwappingBundle() async throws {
        let (dmgURL, sha256) = try buildFixtureDMG(
            name: "Tally-1.4.0.dmg",
            bundleID: AppUpdateConfiguration.expectedBundleIdentifier,
            version: "1.4.0",
            marker: "new-1.4.0",
            adHocSign: true,
            format: "UDZO"
        )
        let installer = AppUpdateInstaller(
            downloader: LocalFileDownloadClient(dmgFile: dmgURL, checksumContent: "\(sha256)  Tally-1.4.0.dmg\n"),
            environment: makeEnvironment(currentVersion: "1.3.0")
        )

        do {
            try await installer.install(
                release: makeRelease("1.4.0"),
                onPhase: { _ in },
                beforeSwap: { false }
            )
            XCTFail("Expected unsavedNotes error")
        } catch let error as AppUpdateInstallError {
            XCTAssertEqual(error, .unsavedNotes)
        }

        XCTAssertEqual(try readBundleVersion(at: installedApp), "1.3.0")
        try assertNoLeftoverTempOrStagingFiles()
    }

    func testCancellingDuringBeforeSwapLeavesOldBundleUntouchedAndCleansStaging() async throws {
        let (dmgURL, sha256) = try buildFixtureDMG(
            name: "Tally-1.4.0.dmg",
            bundleID: AppUpdateConfiguration.expectedBundleIdentifier,
            version: "1.4.0",
            marker: "new-1.4.0",
            adHocSign: true
        )
        let moveCalled = LockedBox<Bool>(false)
        let relaunchCalled = LockedBox<Bool>(false)
        let env = makeEnvironment(
            currentVersion: "1.3.0",
            moveItem: { source, destination in
                moveCalled.modify { $0 = true }
                try FileManager.default.moveItem(at: source, to: destination)
            },
            relaunch: { _, _ in relaunchCalled.modify { $0 = true } }
        )
        let installer = AppUpdateInstaller(
            downloader: LocalFileDownloadClient(dmgFile: dmgURL, checksumContent: "\(sha256)  Tally-1.4.0.dmg\n"),
            environment: env
        )

        let taskBox = LockedBox<Task<Void, Error>?>(nil)
        let release = makeRelease("1.4.0")
        let task = Task<Void, Error> {
            try await installer.install(
                release: release,
                onPhase: { _ in },
                beforeSwap: {
                    // Simulate Cancel accepted by the UI right as beforeSwap finishes, before moveItem.
                    taskBox.value?.cancel()
                    return true
                }
            )
        }
        taskBox.modify { $0 = task }

        do {
            try await task.value
            XCTFail("Expected CancellationError when cancelled during beforeSwap")
        } catch is CancellationError {
            // expected
        }

        XCTAssertFalse(moveCalled.value, "First moveItem must never start after cancellation during beforeSwap")
        XCTAssertFalse(relaunchCalled.value, "Relaunch must not be scheduled after cancellation")
        XCTAssertEqual(try readBundleVersion(at: installedApp), "1.3.0")
        XCTAssertEqual(try readMarker(at: installedApp), "old-1.3.0")
        try assertNoLeftoverTempOrStagingFiles()
    }

    func testMismatchedVersionInsideDMGIsRejected() async throws {
        // Advertise 1.5.0, but package a signed 1.4.0 app inside the DMG (newer than 1.3.0, wrong version).
        let (dmgURL, sha256) = try buildFixtureDMG(
            name: "Tally-1.5.0.dmg",
            bundleID: AppUpdateConfiguration.expectedBundleIdentifier,
            version: "1.4.0",
            marker: "wrong-version-1.4.0",
            adHocSign: true
        )
        let installer = AppUpdateInstaller(
            downloader: LocalFileDownloadClient(dmgFile: dmgURL, checksumContent: "\(sha256)  Tally-1.5.0.dmg\n"),
            environment: makeEnvironment(currentVersion: "1.3.0")
        )

        do {
            try await installer.install(release: makeRelease("1.5.0"), onPhase: { _ in })
            XCTFail("Expected bundleVersionMismatch")
        } catch let error as AppUpdateInstallError {
            XCTAssertEqual(error, .bundleVersionMismatch(found: "1.4.0", expected: "1.5.0"))
        }

        XCTAssertEqual(try readBundleVersion(at: installedApp), "1.3.0")
        XCTAssertEqual(try readMarker(at: installedApp), "old-1.3.0")
        try assertNoLeftoverTempOrStagingFiles()
    }

    func testRelaunchGracePeriodShowsPendingRelaunchAndBlocksSecondUpdate() async throws {
        let (dmgURL, sha256) = try buildFixtureDMG(
            name: "Tally-1.4.0.dmg",
            bundleID: AppUpdateConfiguration.expectedBundleIdentifier,
            version: "1.4.0",
            marker: "new-1.4.0",
            adHocSign: true
        )
        let relaunchCount = LockedBox<Int>(0)
        var terminateCount = 0
        let env = makeEnvironment(
            currentVersion: "1.3.0",
            relaunch: { _, _ in relaunchCount.modify { $0 += 1 } }
        )
        let release = makeRelease("1.4.0")
        let source = RecordingReleaseSource(result: .success(release))
        let prefs = TallyPreferences(defaults: defaults)
        let controller = AppUpdateController(
            preferences: prefs,
            currentVersion: AppVersion("1.3.0"),
            releaseSource: source,
            installer: AppUpdateInstaller(
                downloader: LocalFileDownloadClient(dmgFile: dmgURL, checksumContent: "\(sha256)  Tally-1.4.0.dmg\n"),
                environment: env
            ),
            relaunchGracePeriod: .milliseconds(30),
            terminate: { terminateCount += 1 },
            openURL: { _ in }
        )

        await controller.checkManually()
        XCTAssertEqual(source.calls, 1)

        let succeeded = await controller.installAvailableUpdate()
        XCTAssertTrue(succeeded)
        XCTAssertEqual(relaunchCount.value, 1)
        XCTAssertEqual(terminateCount, 1)

        // App didn't quit in terminate(); after grace period UI moves out of the progress bar.
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(controller.state, .installedPendingRelaunch(release))
        XCTAssertTrue(controller.isPendingRelaunch)
        XCTAssertTrue(controller.showsToolbarIndicator)

        // Second Update Now or manual/automatic check must not run against the already-replaced bundle.
        let secondInstall = await controller.installAvailableUpdate()
        XCTAssertFalse(secondInstall)
        await controller.checkManually()
        let autoCheck = await controller.checkAutomaticallyIfDue()
        XCTAssertFalse(autoCheck)
        XCTAssertEqual(source.calls, 1)
        XCTAssertEqual(controller.state, .installedPendingRelaunch(release))

        // Quit and Reopen schedules a fresh relaunch helper and requests termination again.
        controller.relaunchInstalledUpdate()
        XCTAssertEqual(relaunchCount.value, 2)
        XCTAssertEqual(terminateCount, 2)
        XCTAssertEqual(try readBundleVersion(at: installedApp), "1.4.0")
        try assertNoLeftoverTempOrStagingFiles()
    }

    // MARK: - Fixture builders

    private func buildSignedAppBundle(
        at appURL: URL,
        bundleID: String,
        version: String,
        marker: String,
        adHocSign: Bool = true
    ) throws {
        let macOSDir = appURL.appending(path: "Contents/MacOS", directoryHint: .isDirectory)
        let resourcesDir = appURL.appending(path: "Contents/Resources", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: macOSDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: resourcesDir, withIntermediateDirectories: true)

        let plist: [String: Any] = [
            "CFBundleIdentifier": bundleID,
            "CFBundleName": "Tally",
            "CFBundleExecutable": "Tally",
            "CFBundlePackageType": "APPL",
            "CFBundleShortVersionString": version,
            "CFBundleVersion": "6",
        ]
        let plistData = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try plistData.write(to: appURL.appending(path: "Contents/Info.plist"))

        let executableURL = macOSDir.appending(path: "Tally")
        try FileManager.default.copyItem(at: URL(fileURLWithPath: "/usr/bin/true"), to: executableURL)
        try Data(marker.utf8).write(to: resourcesDir.appending(path: "marker.txt"))

        if adHocSign {
            let sign = try AppUpdateInstaller.liveRunCommand(
                executable: "/usr/bin/codesign",
                arguments: ["--force", "--deep", "--sign", "-", appURL.path]
            )
            XCTAssertEqual(sign.status, 0, "codesign failed: \(sign.stderr)")
        } else {
            // Strip any existing signature on the copied /usr/bin/true binary so strict verification fails.
            _ = try AppUpdateInstaller.liveRunCommand(
                executable: "/usr/bin/codesign",
                arguments: ["--remove-signature", executableURL.path]
            )
        }
    }

    private func buildFixtureDMG(
        name: String,
        bundleID: String,
        version: String,
        marker: String,
        adHocSign: Bool,
        format: String = "UDRO"
    ) throws -> (dmgURL: URL, sha256: String) {
        let srcDir = root.appending(path: "dmg-src-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: srcDir, withIntermediateDirectories: true)
        let bundleURL = srcDir.appending(path: "Tally.app", directoryHint: .isDirectory)
        try buildSignedAppBundle(at: bundleURL, bundleID: bundleID, version: version, marker: marker, adHocSign: adHocSign)

        let dmgURL = root.appending(path: name)
        let create = try AppUpdateInstaller.liveRunCommand(
            executable: "/usr/bin/hdiutil",
            arguments: ["create", "-quiet", "-volname", "Tally \(version)", "-srcfolder", srcDir.path, "-fs", "HFS+", "-format", format, "-ov", dmgURL.path]
        )
        XCTAssertEqual(create.status, 0, "hdiutil create failed: \(create.stderr)")
        let sha256 = try AppUpdateInstaller.sha256Hex(of: dmgURL)
        return (dmgURL, sha256)
    }

    private func makeEnvironment(
        currentVersion: String,
        moveItem: @escaping @Sendable (URL, URL) throws -> Void = { try FileManager.default.moveItem(at: $0, to: $1) },
        runCommand: @escaping @Sendable (String, [String]) throws -> CommandResult = {
            try AppUpdateInstaller.liveRunCommand(executable: $0, arguments: $1)
        },
        relaunch: @escaping @Sendable (URL, Int32) throws -> Void = { _, _ in }
    ) -> UpdateInstallEnvironment {
        let target = installedApp!
        let tmp = tempRoot!
        let version = AppVersion(currentVersion)!
        return UpdateInstallEnvironment(
            runningAppURL: { target },
            currentVersion: { version },
            expectedBundleIdentifier: AppUpdateConfiguration.expectedBundleIdentifier,
            expectedAppName: AppUpdateConfiguration.expectedAppName,
            temporaryRoot: { tmp },
            checkEligibility: { AppUpdateInstaller.defaultCheckEligibility(for: $0) },
            moveItem: moveItem,
            runCommand: runCommand,
            relaunch: relaunch,
            currentPID: { 99999 }
        )
    }

    private func makeRelease(_ version: String) -> AppUpdateRelease {
        let parsed = AppVersion(version)!
        return AppUpdateRelease(
            version: parsed,
            tagName: "v\(parsed.string)",
            releasePageURL: URL(string: "https://github.com/minhtu2501/tally/releases/tag/v\(parsed.string)")!,
            dmgURL: URL(string: "https://github.com/minhtu2501/tally/releases/download/v\(parsed.string)/Tally-\(parsed.string).dmg")!,
            checksumURL: URL(string: "https://github.com/minhtu2501/tally/releases/download/v\(parsed.string)/Tally-\(parsed.string).dmg.sha256")!,
            dmgFileName: "Tally-\(parsed.string).dmg",
            checksumFileName: "Tally-\(parsed.string).dmg.sha256"
        )
    }

    private func readBundleVersion(at appURL: URL) throws -> String? {
        let data = try Data(contentsOf: appURL.appending(path: "Contents/Info.plist"))
        let plist = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        return plist?["CFBundleShortVersionString"] as? String
    }

    private func readMarker(at appURL: URL) throws -> String {
        try String(contentsOf: appURL.appending(path: "Contents/Resources/marker.txt"), encoding: .utf8)
    }

    private func assertNoLeftoverTempOrStagingFiles() throws {
        let tempItems = try FileManager.default.contentsOfDirectory(atPath: tempRoot.path)
        XCTAssertTrue(tempItems.isEmpty, "Temp work folder should be empty after install/failure, found: \(tempItems)")

        let appDirItems = try FileManager.default.contentsOfDirectory(atPath: appsDir.path)
        XCTAssertEqual(appDirItems, ["Tally.app"], "No staging directories should remain beside Tally.app, found: \(appDirItems)")
    }
}

private final class LockedBox<T>: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: T

    init(_ value: T) { self.storage = value }

    var value: T { lock.withLock { storage } }

    @discardableResult
    func modify<R>(_ body: (inout T) -> R) -> R {
        lock.withLock { body(&storage) }
    }
}

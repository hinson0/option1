import Foundation
import Testing
@testable import Option1Core

private final class StubUpdateTransport: HTTPTransport, @unchecked Sendable {
    var capturedRequests: [URLRequest] = []
    var handler: @Sendable (URLRequest) async throws -> (Data, URLResponse)

    init(handler: @escaping @Sendable (URLRequest) async throws -> (Data, URLResponse)) {
        self.handler = handler
    }

    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        capturedRequests.append(request)
        return try await handler(request)
    }
}

@Suite("UpdateTests")
struct UpdateTests {
    // MARK: - SemanticVersion

    @Test("SemanticVersion parses standard, v-prefixed, 2-part, prerelease, and build-metadata forms")
    func semanticVersionParsing() throws {
        let v1 = try #require(SemanticVersion("2.0.0"))
        #expect(v1.major == 2 && v1.minor == 0 && v1.patch == 0)
        #expect(v1.prerelease.isEmpty)
        #expect(v1.displayString == "v2.0.0")

        let v2 = try #require(SemanticVersion("v2.10.3"))
        #expect(v2.major == 2 && v2.minor == 10 && v2.patch == 3)

        let v3 = try #require(SemanticVersion("V2.1"))
        #expect(v3 == SemanticVersion("2.1.0"))

        let v4 = try #require(SemanticVersion("v2.1.0-beta.2+build.99"))
        #expect(v4.major == 2 && v4.minor == 1 && v4.patch == 0)
        #expect(v4.prerelease == ["beta", "2"])

        #expect(SemanticVersion("") == nil)
        #expect(SemanticVersion("dev") == nil)
        #expect(SemanticVersion("v2.0.0.1") == nil)
        #expect(SemanticVersion("2.-1.0") == nil)
        #expect(SemanticVersion("2.0.0-") == nil)
    }

    @Test("SemanticVersion compares numerically including prerelease precedence")
    func semanticVersionComparison() throws {
        let v200 = try #require(SemanticVersion("2.0.0"))
        let v201 = try #require(SemanticVersion("2.0.1"))
        let v220 = try #require(SemanticVersion("2.2.0"))
        let v2100 = try #require(SemanticVersion("2.10.0"))
        let v200Beta1 = try #require(SemanticVersion("2.0.0-beta.1"))
        let v200Beta2 = try #require(SemanticVersion("2.0.0-beta.2"))
        let v200Beta10 = try #require(SemanticVersion("2.0.0-beta.10"))

        #expect(v200 < v201)
        #expect(v220 < v2100)
        #expect(v200Beta1 < v200)
        #expect(v200Beta1 < v200Beta2)
        #expect(v200Beta2 < v200Beta10)
    }

    // MARK: - GitHubReleaseClient

    @Test("GitHubReleaseClient detects newer official release and resolves universal zip + SHA256SUMS")
    func detectsNewerRelease() async throws {
        let payload = """
        {
          "tag_name": "v2.1.0",
          "name": "option1 v2.1.0",
          "body": "### What's Changed\\n- Support Cmd+Q\\n- Add auto update",
          "html_url": "https://github.com/hinson0/option1/releases/tag/v2.1.0",
          "draft": false,
          "prerelease": false,
          "published_at": "2026-12-03T08:00:00Z",
          "assets": [
            {
              "name": "option1-v2.1.0-macos-universal.dmg",
              "browser_download_url": "https://github.com/hinson0/option1/releases/download/v2.1.0/option1-v2.1.0-macos-universal.dmg",
              "size": 5200000
            },
            {
              "name": "option1-v2.1.0-macos-universal.zip",
              "browser_download_url": "https://github.com/hinson0/option1/releases/download/v2.1.0/option1-v2.1.0-macos-universal.zip",
              "size": 4800000
            },
            {
              "name": "SHA256SUMS.txt",
              "browser_download_url": "https://github.com/hinson0/option1/releases/download/v2.1.0/SHA256SUMS.txt",
              "size": 210
            }
          ]
        }
        """

        let transport = StubUpdateTransport { request in
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (Data(payload.utf8), response)
        }

        let client = GitHubReleaseClient(transport: transport)
        let current = try #require(SemanticVersion("2.0.0"))
        let result = try await client.checkForUpdate(currentVersion: current)

        let req = try #require(transport.capturedRequests.first)
        #expect(req.url?.absoluteString == "https://api.github.com/repos/hinson0/option1/releases/latest")
        #expect(req.value(forHTTPHeaderField: "Accept") == "application/vnd.github+json")

        guard case .updateAvailable(let info) = result else {
            Issue.record("Expected updateAvailable, got \(result)")
            return
        }
        #expect(info.version == SemanticVersion("2.1.0"))
        #expect(info.assetName == "option1-v2.1.0-macos-universal.zip")
        #expect(info.assetDownloadURL.absoluteString.hasSuffix("option1-v2.1.0-macos-universal.zip"))
        #expect(info.checksumDownloadURL.absoluteString.hasSuffix("SHA256SUMS.txt"))
        #expect(info.releaseNotes.contains("Support Cmd+Q"))
    }

    @Test("GitHubReleaseClient returns upToDate when current version equals or exceeds remote")
    func returnsUpToDate() async throws {
        let payload = """
        {
          "tag_name": "v2.0.0",
          "name": "option1 v2.0.0",
          "body": "",
          "html_url": "https://github.com/hinson0/option1/releases/tag/v2.0.0",
          "draft": false,
          "prerelease": false,
          "assets": []
        }
        """
        let transport = StubUpdateTransport { request in
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (Data(payload.utf8), response)
        }

        let client = GitHubReleaseClient(transport: transport)
        let current = try #require(SemanticVersion("2.0.0"))
        let result = try await client.checkForUpdate(currentVersion: current)
        #expect(result == .upToDate(currentVersion: current, latestVersion: current))
    }

    @Test("GitHubReleaseClient ignores prerelease and draft releases")
    func ignoresPrereleaseAndDraft() async throws {
        let payload = """
        {
          "tag_name": "v2.2.0-rc.1",
          "name": "option1 v2.2.0-rc.1",
          "body": "",
          "html_url": "https://github.com/hinson0/option1/releases/tag/v2.2.0-rc.1",
          "draft": false,
          "prerelease": true,
          "assets": []
        }
        """
        let transport = StubUpdateTransport { request in
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (Data(payload.utf8), response)
        }
        let client = GitHubReleaseClient(transport: transport)
        let current = try #require(SemanticVersion("2.0.0"))

        await #expect(throws: UpdateError.noCompatibleRelease) {
            _ = try await client.checkForUpdate(currentVersion: current)
        }
    }

    @Test("GitHubReleaseClient rejects untrusted non-GitHub or cleartext download URLs")
    func rejectsUntrustedAssetURLs() async throws {
        let payload = """
        {
          "tag_name": "v2.1.0",
          "name": "option1 v2.1.0",
          "body": "",
          "html_url": "https://github.com/hinson0/option1/releases/tag/v2.1.0",
          "draft": false,
          "prerelease": false,
          "assets": [
            {
              "name": "option1-v2.1.0-macos-universal.zip",
              "browser_download_url": "https://evil.example.com/option1.zip",
              "size": 100
            },
            {
              "name": "SHA256SUMS.txt",
              "browser_download_url": "https://github.com/hinson0/option1/releases/download/v2.1.0/SHA256SUMS.txt",
              "size": 100
            }
          ]
        }
        """
        let transport = StubUpdateTransport { request in
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (Data(payload.utf8), response)
        }
        let client = GitHubReleaseClient(transport: transport)
        let current = try #require(SemanticVersion("2.0.0"))

        do {
            _ = try await client.checkForUpdate(currentVersion: current)
            Issue.record("Expected untrustedURL error")
        } catch let error as UpdateError {
            guard case .untrustedURL = error else {
                Issue.record("Expected untrustedURL, got \(error)")
                return
            }
        }
    }

    @Test("GitHubReleaseClient maps 403 rate limit cleanly")
    func mapsRateLimitError() async throws {
        let transport = StubUpdateTransport { request in
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 403,
                httpVersion: nil,
                headerFields: ["X-RateLimit-Remaining": "0"]
            )!
            return (Data("{\"message\":\"API rate limit exceeded\"}".utf8), response)
        }
        let client = GitHubReleaseClient(transport: transport)
        let current = try #require(SemanticVersion("2.0.0"))

        await #expect(throws: UpdateError.rateLimited) {
            _ = try await client.checkForUpdate(currentVersion: current)
        }
    }

    // MARK: - ChecksumVerifier

    @Test("ChecksumVerifier parses SHA256SUMS.txt and verifies intact vs tampered file")
    func checksumVerification() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("option1-sha-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let zipFile = tempDir.appendingPathComponent("option1-v2.1.0-macos-universal.zip")
        let content = Data("option1 fake zip bytes for sha256 test".utf8)
        try content.write(to: zipFile)

        let digest = ChecksumVerifier.sha256Hex(of: content)
        let manifest = """
        \(digest)  option1-v2.1.0-macos-universal.zip
        0000000000000000000000000000000000000000000000000000000000000000  option1-v2.1.0-macos-universal.dmg
        """

        try ChecksumVerifier.verifyFile(
            at: zipFile,
            fileName: "option1-v2.1.0-macos-universal.zip",
            againstManifest: manifest
        )

        // Missing file entry throws
        #expect(throws: UpdateError.checksumEntryMissing("other.zip")) {
            try ChecksumVerifier.verifyFile(at: zipFile, fileName: "other.zip", againstManifest: manifest)
        }

        // Tampered file throws checksumMismatch
        try Data("tampered bytes".utf8).write(to: zipFile)
        do {
            try ChecksumVerifier.verifyFile(
                at: zipFile,
                fileName: "option1-v2.1.0-macos-universal.zip",
                againstManifest: manifest
            )
            Issue.record("Expected checksumMismatch")
        } catch let error as UpdateError {
            guard case .checksumMismatch(let expected, let actual) = error else {
                Issue.record("Expected checksumMismatch, got \(error)")
                return
            }
            #expect(expected == digest)
            #expect(actual != digest)
        }
    }

    // MARK: - UpdateInstallerPlan

    @Test("InstallEligibility rejects bare binaries, AppTranslocation, and unwritable destinations")
    func installEligibilityChecks() {
        let bare = URL(fileURLWithPath: "/Users/test/.build/debug/option1")
        if case .eligible = UpdateInstallerPlan.checkEligibility(bundleURL: bare, isWritable: { _ in true }) {
            Issue.record("Bare binary should not be eligible")
        }

        let translocated = URL(fileURLWithPath: "/private/var/folders/xx/AppTranslocation/1234/d/option1.app")
        if case .eligible = UpdateInstallerPlan.checkEligibility(bundleURL: translocated, isWritable: { _ in true }) {
            Issue.record("AppTranslocation bundle should not be eligible")
        }

        let readOnlyApp = URL(fileURLWithPath: "/Applications/option1.app")
        if case .eligible = UpdateInstallerPlan.checkEligibility(bundleURL: readOnlyApp, isWritable: { _ in false }) {
            Issue.record("Unwritable app bundle should not be eligible")
        }

        let validApp = URL(fileURLWithPath: "/Applications/option1.app")
        #expect(
            UpdateInstallerPlan.checkEligibility(bundleURL: validApp, isWritable: { _ in true })
                == .eligible(appBundleURL: validApp)
        )
    }

    @Test("Automatic check scheduling respects enabled toggle and 4-hour throttle")
    func automaticCheckThrottle() {
        let now = Date(timeIntervalSince1970: 1_765_100_000)
        #expect(UpdateInstallerPlan.defaultCheckInterval == 4 * 60 * 60)
        #expect(UpdateInstallerPlan.shouldPerformAutomaticCheck(autoCheckEnabled: false, lastCheckDate: nil, now: now) == false)
        #expect(UpdateInstallerPlan.shouldPerformAutomaticCheck(autoCheckEnabled: true, lastCheckDate: nil, now: now) == true)
        #expect(
            UpdateInstallerPlan.shouldPerformAutomaticCheck(
                autoCheckEnabled: true,
                lastCheckDate: now.addingTimeInterval(-(3 * 60 * 60 + 59 * 60)),
                now: now
            ) == false
        )
        #expect(
            UpdateInstallerPlan.shouldPerformAutomaticCheck(
                autoCheckEnabled: true,
                lastCheckDate: now.addingTimeInterval(-4 * 60 * 60),
                now: now
            ) == true
        )
    }

    @Test("Automatic check scheduling uses the later of the last success and last attempt")
    func automaticCheckThrottleUsesLatestTimestamp() {
        let now = Date(timeIntervalSince1970: 1_765_100_000)
        let justUnderFourHours = now.addingTimeInterval(-239 * 60)
        let exactlyFourHours = now.addingTimeInterval(-240 * 60)
        let older = now.addingTimeInterval(-300 * 60)
        let lastCheckDates: [Date?] = [nil, older]

        for lastCheckDate in lastCheckDates {
            #expect(!UpdateInstallerPlan.shouldPerformAutomaticCheck(
                autoCheckEnabled: true,
                lastCheckDate: lastCheckDate,
                lastAttemptDate: justUnderFourHours,
                now: now
            ))
            #expect(UpdateInstallerPlan.shouldPerformAutomaticCheck(
                autoCheckEnabled: true,
                lastCheckDate: lastCheckDate,
                lastAttemptDate: exactlyFourHours,
                now: now
            ))
        }

        #expect(!UpdateInstallerPlan.shouldPerformAutomaticCheck(
            autoCheckEnabled: true,
            lastCheckDate: justUnderFourHours,
            lastAttemptDate: older,
            now: now
        ))
        #expect(UpdateInstallerPlan.shouldPerformAutomaticCheck(
            autoCheckEnabled: true,
            lastCheckDate: exactlyFourHours,
            lastAttemptDate: older,
            now: now
        ))
    }

    @Test("Swap script atomically replaces bundle and rolls back cleanly on failure")
    func swapScriptReplaceAndRollback() throws {
        let fm = FileManager.default
        let tempRoot = fm.temporaryDirectory.appendingPathComponent("option1-swap-\(UUID().uuidString)")
        try fm.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tempRoot) }

        let scriptURL = tempRoot.appendingPathComponent("swap.sh")
        try UpdateInstallerPlan.swapScript.write(to: scriptURL, atomically: true, encoding: .utf8)

        // 1. Happy path replacement
        let targetApp = tempRoot.appendingPathComponent("option1.app")
        let workDir = tempRoot.appendingPathComponent("work")
        let stagedApp = workDir.appendingPathComponent("option1.app")
        let backupApp = tempRoot.appendingPathComponent(".option1-backup.app")

        try fm.createDirectory(at: targetApp, withIntermediateDirectories: true)
        try Data("v2.0.0".utf8).write(to: targetApp.appendingPathComponent("version.txt"))
        try fm.createDirectory(at: stagedApp, withIntermediateDirectories: true)
        try Data("v2.1.0".utf8).write(to: stagedApp.appendingPathComponent("version.txt"))

        let okProcess = Process()
        okProcess.executableURL = URL(fileURLWithPath: "/bin/sh")
        okProcess.arguments = [scriptURL.path, "0", targetApp.path, stagedApp.path, backupApp.path, workDir.path, "0"]
        try okProcess.run()
        okProcess.waitUntilExit()

        #expect(okProcess.terminationStatus == 0)
        #expect(try String(contentsOf: targetApp.appendingPathComponent("version.txt"), encoding: .utf8) == "v2.1.0")
        #expect(!fm.fileExists(atPath: backupApp.path))
        #expect(!fm.fileExists(atPath: workDir.path))

        // 2. Failure rollback path (staged app missing)
        let missingStaged = tempRoot.appendingPathComponent("does-not-exist.app")
        let failProcess = Process()
        failProcess.executableURL = URL(fileURLWithPath: "/bin/sh")
        failProcess.arguments = [scriptURL.path, "0", targetApp.path, missingStaged.path, backupApp.path, workDir.path, "0"]
        try failProcess.run()
        failProcess.waitUntilExit()

        #expect(failProcess.terminationStatus != 0)
        #expect(fm.fileExists(atPath: targetApp.path))
        #expect(try String(contentsOf: targetApp.appendingPathComponent("version.txt"), encoding: .utf8) == "v2.1.0")
        #expect(!fm.fileExists(atPath: backupApp.path))
    }
}

import AppKit
import Foundation
import Option1Core

enum AppUpdateStatus: Equatable {
    case idle
    case checking
    case upToDate(checkedAt: Date)
    case available(AppReleaseInfo)
    case downloading(AppReleaseInfo, progress: Double?)
    case verifying(AppReleaseInfo)
    case installing(AppReleaseInfo)
    case failed(message: String, releaseURL: URL, retryRelease: AppReleaseInfo?)

    var availableRelease: AppReleaseInfo? {
        switch self {
        case .available(let release),
             .downloading(let release, _),
             .verifying(let release),
             .installing(let release):
            return release
        case .failed(_, _, let release):
            return release
        case .idle, .checking, .upToDate:
            return nil
        }
    }

    var isBusy: Bool {
        switch self {
        case .checking, .downloading, .verifying, .installing:
            return true
        case .idle, .upToDate, .available, .failed:
            return false
        }
    }
}

@MainActor
final class AppUpdater {
    let client: GitHubReleaseClient
    private let onStatusChange: @MainActor (AppUpdateStatus) -> Void
    private let onRequestTerminate: @MainActor () -> Void

    private(set) var status: AppUpdateStatus = .idle {
        didSet {
            onStatusChange(status)
        }
    }

    private var scheduleTask: Task<Void, Never>?
    private var activeTask: Task<Void, Never>?
    private var lastAutoAttemptDate: Date?

    init(
        client: GitHubReleaseClient = GitHubReleaseClient(),
        onStatusChange: @escaping @MainActor (AppUpdateStatus) -> Void,
        onRequestTerminate: @escaping @MainActor () -> Void
    ) {
        self.client = client
        self.onStatusChange = onStatusChange
        self.onRequestTerminate = onRequestTerminate
    }

    var currentBundleVersionString: String? {
        let raw = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : trimmed
    }

    var currentSemanticVersion: SemanticVersion {
        if let raw = currentBundleVersionString, let parsed = SemanticVersion(raw) {
            return parsed
        }
        return SemanticVersion(major: 0, minor: 0, patch: 0)
    }

    var currentVersionDisplay: String {
        if let raw = currentBundleVersionString, let parsed = SemanticVersion(raw) {
            return parsed.displayString
        }
        return "dev"
    }

    func startScheduledChecks(
        policyProvider: @escaping @MainActor () -> (enabled: Bool, lastCheckDate: Date?, lastAttemptDate: Date?),
        onAutoAttempt: @escaping @MainActor (Date) -> Void,
        onCheckSucceeded: @escaping @MainActor (Date) -> Void
    ) {
        scheduleTask?.cancel()
        scheduleTask = Task { @MainActor [weak self] in
            // Delay slightly so launch stays instantaneous
            try? await Task.sleep(for: .seconds(5))
            while !Task.isCancelled {
                guard let self else { return }
                let policy = policyProvider()
                let lastAttemptDate = [self.lastAutoAttemptDate, policy.lastAttemptDate].compactMap { $0 }.max()
                if !self.status.isBusy,
                   UpdateInstallerPlan.shouldPerformAutomaticCheck(
                       autoCheckEnabled: policy.enabled,
                       lastCheckDate: policy.lastCheckDate,
                       lastAttemptDate: lastAttemptDate
                   ) {
                    let attemptedAt = Date()
                    self.lastAutoAttemptDate = attemptedAt
                    onAutoAttempt(attemptedAt)
                    await self.performCheck(userInitiated: false, onCheckSucceeded: onCheckSucceeded)
                }
                // Re-evaluate the 4-hour check window every 30 minutes.
                try? await Task.sleep(for: .seconds(1800))
            }
        }
    }

    func stopScheduledChecks() {
        scheduleTask?.cancel()
        scheduleTask = nil
    }

    func checkForUpdates(
        userInitiated: Bool,
        onCheckSucceeded: @escaping @MainActor (Date) -> Void
    ) {
        guard !status.isBusy else { return }
        activeTask?.cancel()
        activeTask = Task { @MainActor [weak self] in
            guard let self else { return }
            await self.performCheck(userInitiated: userInitiated, onCheckSucceeded: onCheckSucceeded)
        }
    }

    func installUpdate(_ release: AppReleaseInfo) {
        guard !status.isBusy else { return }

        switch UpdateInstallerPlan.checkEligibility(bundleURL: Bundle.main.bundleURL) {
        case .ineligible(let reason):
            status = .failed(message: reason, releaseURL: release.htmlURL, retryRelease: release)
            return
        case .eligible(let targetAppURL):
            activeTask?.cancel()
            activeTask = Task { @MainActor [weak self] in
                guard let self else { return }
                await self.performInstall(release: release, targetAppURL: targetAppURL)
            }
        }
    }

    func openReleasePage(_ url: URL? = nil) {
        NSWorkspace.shared.open(url ?? client.releasesPageURL)
    }

    private func performCheck(
        userInitiated: Bool,
        onCheckSucceeded: @escaping @MainActor (Date) -> Void
    ) async {
        if userInitiated {
            status = .checking
        }

        do {
            let result = try await client.checkForUpdate(currentVersion: currentSemanticVersion)
            guard !Task.isCancelled else { return }
            let checkedAt = Date()
            onCheckSucceeded(checkedAt)

            switch result {
            case .upToDate:
                status = .upToDate(checkedAt: checkedAt)
            case .updateAvailable(let info):
                status = .available(info)
            }
        } catch is CancellationError {
            return
        } catch let error as UpdateError {
            guard !Task.isCancelled else { return }
            if userInitiated {
                status = .failed(message: error.userMessage, releaseURL: client.releasesPageURL, retryRelease: status.availableRelease)
            }
        } catch {
            guard !Task.isCancelled else { return }
            if userInitiated {
                status = .failed(message: error.localizedDescription, releaseURL: client.releasesPageURL, retryRelease: status.availableRelease)
            }
        }
    }

    private func performInstall(release: AppReleaseInfo, targetAppURL: URL) async {
        let fm = FileManager.default
        let workDir = fm.temporaryDirectory.appendingPathComponent("option1-update-\(UUID().uuidString)", isDirectory: true)
        var shouldCleanupWorkDir = true

        defer {
            if shouldCleanupWorkDir {
                try? fm.removeItem(at: workDir)
            }
        }

        do {
            try fm.createDirectory(at: workDir, withIntermediateDirectories: true)
            let zipURL = workDir.appendingPathComponent(release.assetName, isDirectory: false)

            status = .downloading(release, progress: 0)
            try await Self.downloadFile(
                from: release.assetDownloadURL,
                to: zipURL,
                onProgress: { [weak self] progress in
                    Task { @MainActor [weak self] in
                        guard let self else { return }
                        if case .downloading(let current, _) = self.status, current == release {
                            self.status = .downloading(release, progress: progress)
                        }
                    }
                }
            )
            guard !Task.isCancelled else { return }

            status = .verifying(release)
            let manifest = try await client.fetchChecksumManifest(from: release.checksumDownloadURL)
            guard !Task.isCancelled else { return }

            try await Task.detached(priority: .userInitiated) {
                try ChecksumVerifier.verifyFile(
                    at: zipURL,
                    fileName: release.assetName,
                    againstManifest: manifest
                )
            }.value
            guard !Task.isCancelled else { return }

            status = .installing(release)
            let extractDir = workDir.appendingPathComponent("extracted", isDirectory: true)
            try fm.createDirectory(at: extractDir, withIntermediateDirectories: true)

            let stagedAppURL = try await Task.detached(priority: .userInitiated) {
                try Self.extractAndValidateApp(zipURL: zipURL, into: extractDir)
            }.value
            guard !Task.isCancelled else { return }

            let backupAppURL = UpdateInstallerPlan.backupBundleURL(for: targetAppURL)
            let scriptURL = workDir.appendingPathComponent("swap.sh", isDirectory: false)
            try UpdateInstallerPlan.swapScript.write(to: scriptURL, atomically: true, encoding: .utf8)
            try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: scriptURL.path)

            let helper = Process()
            helper.executableURL = URL(fileURLWithPath: "/bin/sh")
            helper.arguments = [
                scriptURL.path,
                String(ProcessInfo.processInfo.processIdentifier),
                targetAppURL.path,
                stagedAppURL.path,
                backupAppURL.path,
                workDir.path,
                "1"
            ]
            helper.standardInput = FileHandle.nullDevice
            helper.standardOutput = FileHandle.nullDevice
            helper.standardError = FileHandle.nullDevice
            try helper.run()

            // Helper owns cleanup of workDir after replacing and relaunching
            shouldCleanupWorkDir = false
            onRequestTerminate()
        } catch is CancellationError {
            return
        } catch let error as UpdateError {
            status = .failed(message: error.userMessage, releaseURL: release.htmlURL, retryRelease: release)
        } catch {
            status = .failed(message: "更新失败：\(error.localizedDescription)", releaseURL: release.htmlURL, retryRelease: release)
        }
    }

    nonisolated private static func extractAndValidateApp(zipURL: URL, into extractDir: URL) throws -> URL {
        try runSubprocess(executable: "/usr/bin/ditto", arguments: ["-xk", zipURL.path, extractDir.path])

        let fm = FileManager.default
        let candidates = try fm.contentsOfDirectory(at: extractDir, includingPropertiesForKeys: nil)
        guard let stagedApp = candidates.first(where: { $0.lastPathComponent == "option1.app" })
                ?? candidates.first(where: { $0.pathExtension.lowercased() == "app" }) else {
            throw UpdateError.installationFailed("更新包中未找到 option1.app")
        }

        let infoPlistURL = stagedApp.appendingPathComponent("Contents/Info.plist")
        guard let plistData = try? Data(contentsOf: infoPlistURL),
              let plist = try? PropertyListSerialization.propertyList(from: plistData, format: nil) as? [String: Any],
              let bundleID = plist["CFBundleIdentifier"] as? String,
              bundleID == UpdateInstallerPlan.expectedBundleIdentifier else {
            throw UpdateError.installationFailed("新版本应用 Bundle ID 校验不通过")
        }

        let execURL = stagedApp.appendingPathComponent("Contents/MacOS/option1")
        guard fm.isExecutableFile(atPath: execURL.path) else {
            throw UpdateError.installationFailed("新版本可执行文件缺失或不可执行")
        }

        // Clear quarantine extended attributes on the staged copy before swapping
        _ = try? runSubprocess(executable: "/usr/bin/xattr", arguments: ["-cr", stagedApp.path])
        return stagedApp
    }

    nonisolated private static func runSubprocess(executable: String, arguments: [String]) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        let errorPipe = Pipe()
        process.standardOutput = FileHandle.nullDevice
        process.standardError = errorPipe
        try process.run()
        process.waitUntilExit()

        guard process.terminationStatus == 0 else {
            let errData = errorPipe.fileHandleForReading.readDataToEndOfFile()
            let errText = String(data: errData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let detail = errText.isEmpty ? "exit \(process.terminationStatus)" : errText
            throw UpdateError.installationFailed(detail)
        }
    }

    nonisolated private static func downloadFile(
        from url: URL,
        to destinationURL: URL,
        onProgress: @escaping @Sendable (Double?) -> Void
    ) async throws {
        guard GitHubReleaseClient.isTrustedDownloadURL(url) else {
            throw UpdateError.untrustedURL(url.absoluteString)
        }

        let delegate = FileDownloadDelegate(destinationURL: destinationURL, onProgress: onProgress)
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 300
        let session = URLSession(configuration: config, delegate: delegate, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }

        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                var request = URLRequest(url: url, timeoutInterval: 30)
                request.setValue("option1-updater", forHTTPHeaderField: "User-Agent")
                delegate.start(request: request, in: session, continuation: continuation)
            }
        } onCancel: {
            delegate.cancel()
        }
    }
}

private final class FileDownloadDelegate: NSObject, URLSessionDownloadDelegate, URLSessionTaskDelegate, @unchecked Sendable {
    private let destinationURL: URL
    private let onProgress: @Sendable (Double?) -> Void
    private let lock = NSLock()
    private var finished = false
    private var cancelled = false
    private var continuation: CheckedContinuation<Void, Error>?
    private weak var activeTask: URLSessionDownloadTask?

    init(destinationURL: URL, onProgress: @escaping @Sendable (Double?) -> Void) {
        self.destinationURL = destinationURL
        self.onProgress = onProgress
    }

    func start(
        request: URLRequest,
        in session: URLSession,
        continuation: CheckedContinuation<Void, Error>
    ) {
        lock.lock()
        if cancelled {
            finished = true
            lock.unlock()
            continuation.resume(throwing: CancellationError())
            return
        }
        self.continuation = continuation
        let task = session.downloadTask(with: request)
        self.activeTask = task
        lock.unlock()
        task.resume()
    }

    func cancel() {
        lock.lock()
        cancelled = true
        let task = activeTask
        lock.unlock()
        task?.cancel()
    }

    private func complete(_ result: Result<Void, Error>) {
        lock.lock()
        guard !finished else {
            lock.unlock()
            return
        }
        finished = true
        let cont = continuation
        continuation = nil
        lock.unlock()
        cont?.resume(with: result)
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        guard let nextURL = request.url, GitHubReleaseClient.isTrustedDownloadURL(nextURL) else {
            completionHandler(nil)
            complete(.failure(UpdateError.untrustedURL(request.url?.absoluteString ?? "unknown")))
            return
        }
        completionHandler(request)
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        if totalBytesExpectedToWrite > 0 {
            let fraction = min(max(Double(totalBytesWritten) / Double(totalBytesExpectedToWrite), 0), 1)
            onProgress(fraction)
        } else {
            onProgress(nil)
        }
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        if let http = downloadTask.response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            complete(.failure(UpdateError.httpError(statusCode: http.statusCode)))
            return
        }
        do {
            let fm = FileManager.default
            if fm.fileExists(atPath: destinationURL.path) {
                try fm.removeItem(at: destinationURL)
            }
            try fm.moveItem(at: location, to: destinationURL)
            onProgress(1.0)
            complete(.success(()))
        } catch {
            complete(.failure(UpdateError.installationFailed("保存更新包失败：\(error.localizedDescription)")))
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let error else { return }
        if (error as NSError).code == NSURLErrorCancelled {
            complete(.failure(CancellationError()))
        } else {
            complete(.failure(UpdateError.networkFailure(error.localizedDescription)))
        }
    }
}

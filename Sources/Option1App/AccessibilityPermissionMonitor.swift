import AppKit
import Foundation
import Option1Core

/// Coordinates real-time accessibility permission synchronization via app activation,
/// system distributed notifications, and bounded on-demand polling.
@MainActor
final class AccessibilityPermissionMonitor {
    private(set) var policy: AccessibilitySyncPolicy

    private let onAppDidBecomeActive: @MainActor () -> Void
    private let onAccessibilityCheck: @MainActor () -> Void
    private let pollInterval: Duration
    private let distributedDebounce: Duration

    private nonisolated(unsafe) var activeObserver: NSObjectProtocol?
    private nonisolated(unsafe) var distributedObserver: NSObjectProtocol?
    private nonisolated(unsafe) var pollTask: Task<Void, Never>?
    private nonisolated(unsafe) var distributedDebounceTask: Task<Void, Never>?
    private var isStarted = false

    init(
        isTrusted: Bool = false,
        isMainWindowVisible: Bool = false,
        pollInterval: Duration = .milliseconds(500),
        distributedDebounce: Duration = .milliseconds(150),
        onAppDidBecomeActive: @escaping @MainActor () -> Void,
        onAccessibilityCheck: @escaping @MainActor () -> Void
    ) {
        self.policy = AccessibilitySyncPolicy(
            isTrusted: isTrusted,
            isMainWindowVisible: isMainWindowVisible
        )
        self.pollInterval = pollInterval
        self.distributedDebounce = distributedDebounce
        self.onAppDidBecomeActive = onAppDidBecomeActive
        self.onAccessibilityCheck = onAccessibilityCheck
    }

    deinit {
        pollTask?.cancel()
        distributedDebounceTask?.cancel()
        if let activeObserver {
            NotificationCenter.default.removeObserver(activeObserver)
        }
        if let distributedObserver {
            DistributedNotificationCenter.default().removeObserver(distributedObserver)
        }
    }

    func start() {
        guard !isStarted else { return }
        isStarted = true

        activeObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.onAppDidBecomeActive()
            }
        }

        distributedObserver = DistributedNotificationCenter.default().addObserver(
            forName: NSNotification.Name("com.apple.accessibility.api"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.scheduleDistributedRecheck()
            }
        }

        syncPollingState()
    }

    func stop() {
        isStarted = false
        pollTask?.cancel()
        pollTask = nil
        distributedDebounceTask?.cancel()
        distributedDebounceTask = nil

        if let activeObserver {
            NotificationCenter.default.removeObserver(activeObserver)
            self.activeObserver = nil
        }
        if let distributedObserver {
            DistributedNotificationCenter.default().removeObserver(distributedObserver)
            self.distributedObserver = nil
        }
    }

    func updateTrust(_ trusted: Bool) {
        policy.applyTrustUpdate(trusted)
        syncPollingState()
    }

    func setMainWindowVisible(_ visible: Bool) {
        policy.setMainWindowVisible(visible)
        syncPollingState()
    }

    func decideRequestAction(
        currentTrusted: Bool,
        now: Date = Date()
    ) -> AccessibilityPermissionPromptAction {
        let action = policy.decideRequestAction(currentTrusted: currentTrusted, now: now)
        syncPollingState()
        return action
    }

    private func scheduleDistributedRecheck() {
        distributedDebounceTask?.cancel()
        let debounce = distributedDebounce
        distributedDebounceTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: debounce)
            guard !Task.isCancelled, let self else { return }
            self.onAccessibilityCheck()
        }
    }

    private func syncPollingState() {
        guard isStarted, policy.shouldPoll() else {
            pollTask?.cancel()
            pollTask = nil
            return
        }
        guard pollTask == nil else { return }

        let interval = pollInterval
        pollTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: interval)
                guard !Task.isCancelled, let self else { break }
                self.onAccessibilityCheck()
                if !self.isStarted || !self.policy.shouldPoll() {
                    break
                }
            }
            self?.pollTask = nil
        }
    }
}

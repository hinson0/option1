import Foundation

/// Action to perform when the user clicks the accessibility permission button.
public enum AccessibilityPermissionPromptAction: Equatable, Sendable {
    /// Permission is already granted; only UI state needs to sync.
    case alreadyTrusted
    /// First prompt in the current process; trigger system registration and open System Settings.
    case promptAndOpenSettings
    /// Subsequent clicks in the current process; open System Settings directly without re-prompting.
    case openSettingsOnly
}

/// Pure state machine governing accessibility permission click behavior and bounded polling lifecycle.
public struct AccessibilitySyncPolicy: Equatable, Sendable {
    public private(set) var isTrusted: Bool
    public private(set) var hasPromptedInSession: Bool
    public private(set) var isMainWindowVisible: Bool
    public private(set) var observationWindowDeadline: Date?
    public let observationDuration: TimeInterval

    public init(
        isTrusted: Bool = false,
        isMainWindowVisible: Bool = false,
        observationDuration: TimeInterval = 60
    ) {
        self.isTrusted = isTrusted
        self.hasPromptedInSession = false
        self.isMainWindowVisible = isMainWindowVisible
        self.observationWindowDeadline = nil
        self.observationDuration = max(0, observationDuration)
    }

    /// Updates trust state and clears any active post-click observation window once trusted.
    @discardableResult
    public mutating func applyTrustUpdate(_ trusted: Bool) -> Bool {
        let changed = isTrusted != trusted
        isTrusted = trusted
        if trusted {
            observationWindowDeadline = nil
        }
        return changed
    }

    public mutating func setMainWindowVisible(_ visible: Bool) {
        isMainWindowVisible = visible
    }

    /// Decides the click action and opens/extends the bounded observation window if still untrusted.
    public mutating func decideRequestAction(
        currentTrusted: Bool,
        now: Date = Date()
    ) -> AccessibilityPermissionPromptAction {
        applyTrustUpdate(currentTrusted)
        if currentTrusted {
            return .alreadyTrusted
        }

        let candidateDeadline = now.addingTimeInterval(observationDuration)
        if let existing = observationWindowDeadline {
            observationWindowDeadline = max(existing, candidateDeadline)
        } else {
            observationWindowDeadline = candidateDeadline
        }

        if !hasPromptedInSession {
            hasPromptedInSession = true
            return .promptAndOpenSettings
        }
        return .openSettingsOnly
    }

    /// Returns true only while untrusted and either the main window is visible or within the observation window.
    public func shouldPoll(now: Date = Date()) -> Bool {
        guard !isTrusted else {
            return false
        }
        if isMainWindowVisible {
            return true
        }
        if let deadline = observationWindowDeadline, now < deadline {
            return true
        }
        return false
    }
}

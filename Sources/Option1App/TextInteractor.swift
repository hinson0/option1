import AppKit
import ApplicationServices
import Carbon.HIToolbox
import CoreGraphics
import Option1Core

@MainActor
final class SystemTextInteractor: TextInteracting {
    private static let keyCodeA: CGKeyCode = 0
    private static let keyCodeC: CGKeyCode = 8
    private static let keyCodeV: CGKeyCode = 9

    static func isAccessibilityTrusted() -> Bool {
        AXIsProcessTrusted()
    }

    static func promptAccessibilityPermission() {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    static func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    func hasAccessibilityPermission() async -> Bool {
        AXIsProcessTrusted()
    }

    func frontmostApplicationPID() async -> Int32? {
        NSWorkspace.shared.frontmostApplication?.processIdentifier
    }

    func captureSelectionOrWholeBox() async -> CapturedText? {
        // Never capture or transmit from secure/password input contexts
        if IsSecureEventInputEnabled() || isFocusedElementSecurePasswordField() {
            return nil
        }

        // Brief settle so physically held trigger keys/modifiers finish releasing
        try? await Task.sleep(for: .milliseconds(40))

        let isReadOnly = isFocusedElementReadOnly()

        // 1. Selection-first probe via isolated Cmd+C
        if let selected = await copyAndReadChange(timeoutMs: isReadOnly ? 160 : 140),
           !selected.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return CapturedText(text: selected, fromSelection: true, isEditableTarget: !isReadOnly)
        }

        // Never issue Cmd+A on confirmed read-only content (e.g. web articles, PDFs)
        if isReadOnly {
            return nil
        }

        // 2. Fallback to whole input box via Cmd+A then Cmd+C
        synthesizeCommandKey(Self.keyCodeA)
        try? await Task.sleep(for: .milliseconds(35))

        if let wholeBox = await copyAndReadChange(timeoutMs: 160),
           !wholeBox.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return CapturedText(text: wholeBox, fromSelection: false, isEditableTarget: true)
        }

        return nil
    }

    private func isFocusedElementSecurePasswordField() -> Bool {
        guard let element = focusedAXElement() else { return false }
        var subroleRef: CFTypeRef?
        if AXUIElementCopyAttributeValue(element, kAXSubroleAttribute as CFString, &subroleRef) == .success,
           let subrole = subroleRef as? String,
           subrole == (kAXSecureTextFieldSubrole as String) {
            return true
        }
        return false
    }

    private func focusedAXElement() -> AXUIElement? {
        let systemWide = AXUIElementCreateSystemWide()
        var focusedValue: CFTypeRef?
        let focusedStatus = AXUIElementCopyAttributeValue(
            systemWide,
            kAXFocusedUIElementAttribute as CFString,
            &focusedValue
        )
        guard focusedStatus == .success,
              let focusedValue,
              CFGetTypeID(focusedValue) == AXUIElementGetTypeID() else {
            return nil
        }
        return unsafeDowncast(focusedValue, to: AXUIElement.self)
    }

    private func isFocusedElementReadOnly() -> Bool {
        guard let element = focusedAXElement() else {
            return false
        }

        // Check WebKit / Chromium / AppKit explicit AXEditable flag first
        var editableRef: CFTypeRef?
        if AXUIElementCopyAttributeValue(element, "AXEditable" as CFString, &editableRef) == .success,
           let editable = editableRef as? Bool {
            return !editable
        }

        var roleRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXRoleAttribute as CFString, &roleRef) == .success,
              let role = roleRef as? String else {
            return false
        }

        let editableRoles: Set<String> = [
            kAXTextFieldRole as String,
            kAXTextAreaRole as String,
            kAXComboBoxRole as String,
            "AXSearchField"
        ]
        if editableRoles.contains(role) {
            var valueSettable: DarwinBoolean = false
            let valueStatus = AXUIElementIsAttributeSettable(element, kAXValueAttribute as CFString, &valueSettable)
            if valueStatus == .success && !valueSettable.boolValue {
                return true
            }
            return false
        }

        let readOnlyRoles: Set<String> = [
            kAXStaticTextRole as String,
            "AXWebArea",
            "AXDocument",
            kAXScrollAreaRole as String,
            kAXGroupRole as String,
            "AXLink",
            "AXHeading",
            kAXCellRole as String,
            kAXRowRole as String,
            kAXOutlineRole as String,
            kAXListRole as String,
            kAXImageRole as String,
            kAXWindowRole as String
        ]

        guard readOnlyRoles.contains(role) else {
            return false
        }

        // If AXValue is explicitly settable (e.g. contenteditable), treat as editable
        var valueSettable: DarwinBoolean = false
        if AXUIElementIsAttributeSettable(element, kAXValueAttribute as CFString, &valueSettable) == .success,
           valueSettable.boolValue {
            return false
        }

        return true
    }

    func pasteAndSettle() async {
        synthesizeCommandKey(Self.keyCodeV)
        try? await Task.sleep(for: .milliseconds(160))
    }

    private func copyAndReadChange(timeoutMs: Int) async -> String? {
        let pasteboard = NSPasteboard.general
        let beforeCount = pasteboard.changeCount
        synthesizeCommandKey(Self.keyCodeC)

        let steps = max(1, timeoutMs / 10)
        for _ in 0..<steps {
            try? await Task.sleep(for: .milliseconds(10))
            if pasteboard.changeCount != beforeCount {
                return pasteboard.string(forType: .string)
            }
        }
        return nil
    }

    /// Synthesizes a clean Cmd+<key> event using a private CGEventSource so physically held
    /// trigger modifiers (e.g. Option/Control) do not bleed into the target application.
    private func synthesizeCommandKey(_ keyCode: CGKeyCode) {
        guard let source = CGEventSource(stateID: .privateState),
              let keyDown = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: true),
              let keyUp = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: false) else {
            return
        }
        keyDown.flags = .maskCommand
        keyUp.flags = .maskCommand
        keyDown.post(tap: .cghidEventTap)
        keyUp.post(tap: .cghidEventTap)
    }
}

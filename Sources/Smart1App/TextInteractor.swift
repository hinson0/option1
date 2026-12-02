import AppKit
import ApplicationServices
import CoreGraphics
import Smart1Core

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
        // Brief settle so physically held trigger keys/modifiers finish releasing
        try? await Task.sleep(for: .milliseconds(40))

        // 1. Selection-first probe via isolated Cmd+C
        if let selected = await copyAndReadChange(timeoutMs: 140),
           !selected.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return CapturedText(text: selected, fromSelection: true)
        }

        // 2. Fallback to whole input box via Cmd+A then Cmd+C
        synthesizeCommandKey(Self.keyCodeA)
        try? await Task.sleep(for: .milliseconds(35))

        if let wholeBox = await copyAndReadChange(timeoutMs: 160),
           !wholeBox.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return CapturedText(text: wholeBox, fromSelection: false)
        }

        return nil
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

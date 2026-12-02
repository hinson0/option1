import Foundation

public struct CapturedText: Equatable, Sendable {
    public let text: String
    public let fromSelection: Bool

    public init(text: String, fromSelection: Bool) {
        self.text = text
        self.fromSelection = fromSelection
    }
}

public protocol ClipboardManaging: Sendable {
    func snapshot() async -> any Sendable
    func writeString(_ value: String) async
    func restore(_ snapshot: any Sendable) async
}

public protocol TextInteracting: Sendable {
    func hasAccessibilityPermission() async -> Bool
    func frontmostApplicationPID() async -> Int32?
    func captureSelectionOrWholeBox() async -> CapturedText?
    func pasteAndSettle() async
}

public protocol HUDPresenting: Sendable {
    func showTranslating(label: String) async
    func showError(_ message: String) async
    func hide() async
}

public actor TranslationCoordinator {
    private let textInteractor: any TextInteracting
    private let clipboard: any ClipboardManaging
    private let translator: any Translator
    private let hud: any HUDPresenting

    private var activeTask: Task<Void, Never>?
    private var activeRunID: UUID?
    private var savedOriginalClipboard: (any Sendable)?

    public init(
        textInteractor: any TextInteracting,
        clipboard: any ClipboardManaging,
        translator: any Translator,
        hud: any HUDPresenting
    ) {
        self.textInteractor = textInteractor
        self.clipboard = clipboard
        self.translator = translator
        self.hud = hud
    }

    public func trigger(
        mode: TranslationMode,
        config: AppConfig,
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) {
        activeTask?.cancel()
        let runID = UUID()
        activeRunID = runID
        activeTask = Task {
            await self.execute(runID: runID, mode: mode, config: config, environment: environment)
        }
    }

    public func triggerAndWait(
        mode: TranslationMode,
        config: AppConfig,
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) async {
        trigger(mode: mode, config: config, environment: environment)
        await activeTask?.value
    }

    public func cancelCurrent() async {
        activeTask?.cancel()
        activeTask = nil
        activeRunID = nil
        await restoreClipboardIfNeeded()
        await hud.hide()
    }

    private func execute(
        runID: UUID,
        mode: TranslationMode,
        config: AppConfig,
        environment: [String: String]
    ) async {
        // 1. Pre-flight checks (no clipboard touched yet)
        guard await textInteractor.hasAccessibilityPermission() else {
            if isActive(runID) {
                await hud.showError(Smart1Error.missingAccessibilityPermission.hudMessage)
            }
            return
        }

        guard !config.api.resolvedAPIKey(environment: environment).isEmpty else {
            if isActive(runID) {
                await hud.showError(Smart1Error.missingAPIKey.hudMessage)
            }
            return
        }

        // 2. Focus guard + preserve pre-trigger clipboard (reuse saved snapshot across rapid re-triggers)
        let triggerPID = await textInteractor.frontmostApplicationPID()
        if savedOriginalClipboard == nil {
            savedOriginalClipboard = await clipboard.snapshot()
        }

        // 3. Selection-first capture (falls back to whole input box)
        guard let captured = await textInteractor.captureSelectionOrWholeBox(),
              !captured.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            if isActive(runID) {
                await restoreClipboardIfNeeded()
                await hud.showError(Smart1Error.emptyInput.hudMessage)
            }
            return
        }

        guard isActive(runID), !Task.isCancelled else { return }

        // 4. Show non-activating progress feedback and call translation API
        await hud.showTranslating(label: mode.hudLabel)

        let translated: String
        do {
            translated = try await translator.translate(captured.text, mode: mode, config: config.api)
        } catch is CancellationError {
            if isActive(runID) {
                await restoreClipboardIfNeeded()
                await hud.hide()
            }
            return
        } catch let error as Smart1Error {
            if isActive(runID) {
                await restoreClipboardIfNeeded()
                await hud.showError(error.hudMessage)
            }
            return
        } catch {
            if isActive(runID) {
                await restoreClipboardIfNeeded()
                await hud.showError(Smart1Error.networkFailure(error.localizedDescription).hudMessage)
            }
            return
        }

        guard isActive(runID), !Task.isCancelled else { return }

        // 5. Verify user did not switch to a different app while waiting
        let currentPID = await textInteractor.frontmostApplicationPID()
        if let triggerPID, currentPID != triggerPID {
            await restoreClipboardIfNeeded()
            await hud.showError(Smart1Error.focusChanged.hudMessage)
            return
        }

        // 6. Write translation, paste in place, restore original clipboard, and hide HUD
        await clipboard.writeString(translated)
        await textInteractor.pasteAndSettle()
        await restoreClipboardIfNeeded()
        if isActive(runID) {
            await hud.hide()
        }
    }

    private func isActive(_ runID: UUID) -> Bool {
        activeRunID == runID
    }

    private func restoreClipboardIfNeeded() async {
        guard let snapshot = savedOriginalClipboard else { return }
        savedOriginalClipboard = nil
        await clipboard.restore(snapshot)
    }
}

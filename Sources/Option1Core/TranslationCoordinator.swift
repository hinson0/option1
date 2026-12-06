import Foundation

public struct CapturedText: Equatable, Sendable {
    public let text: String
    public let fromSelection: Bool
    public let isEditableTarget: Bool

    public init(text: String, fromSelection: Bool, isEditableTarget: Bool = true) {
        self.text = text
        self.fromSelection = fromSelection
        self.isEditableTarget = isEditableTarget
    }
}

public struct TranslationCardPayload: Equatable, Sendable {
    public let sourceText: String
    public let translatedText: String
    public let mode: TranslationMode
    public let modeLabel: String
    public let hotkeyDisplay: String
    public let modelName: String
    public let elapsedSeconds: TimeInterval
    public let direction: TranslationDirection
    public let nativeLanguage: TranslationLanguage
    public let targetLanguageChoice: TargetLanguageChoice
    public let customTargetLanguage: String
    public let resolvedTargetLanguage: ResolvedTargetLanguage
    public let presentation: TranslationPresentation

    public init(
        sourceText: String,
        translatedText: String,
        mode: TranslationMode,
        modeLabel: String,
        hotkeyDisplay: String,
        modelName: String,
        elapsedSeconds: TimeInterval,
        direction: TranslationDirection,
        nativeLanguage: TranslationLanguage = .simplifiedChinese,
        targetLanguageChoice: TargetLanguageChoice = .preset(.english),
        customTargetLanguage: String = "",
        resolvedTargetLanguage: ResolvedTargetLanguage = .english,
        presentation: TranslationPresentation = .auto
    ) {
        self.sourceText = sourceText
        self.translatedText = translatedText
        self.mode = mode
        self.modeLabel = modeLabel
        self.hotkeyDisplay = hotkeyDisplay
        self.modelName = modelName
        self.elapsedSeconds = elapsedSeconds
        self.direction = direction
        self.nativeLanguage = nativeLanguage
        self.targetLanguageChoice = targetLanguageChoice
        self.customTargetLanguage = customTargetLanguage
        self.resolvedTargetLanguage = resolvedTargetLanguage
        self.presentation = presentation
    }
}

public protocol ResultCardPresenting: Sendable {
    func showResult(_ payload: TranslationCardPayload) async
    func hide() async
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
    public static let maxInputCharacters = 30_000

    private let textInteractor: any TextInteracting
    private let clipboard: any ClipboardManaging
    private let translator: any Translator
    private let hud: any HUDPresenting
    private let resultCard: (any ResultCardPresenting)?

    private var activeTask: Task<Void, Never>?
    private var activeRunID: UUID?
    private var savedOriginalClipboard: (any Sendable)?

    public init(
        textInteractor: any TextInteracting,
        clipboard: any ClipboardManaging,
        translator: any Translator,
        hud: any HUDPresenting,
        resultCard: (any ResultCardPresenting)? = nil
    ) {
        self.textInteractor = textInteractor
        self.clipboard = clipboard
        self.translator = translator
        self.hud = hud
        self.resultCard = resultCard
    }

    public func trigger(
        mode: TranslationMode,
        config: AppConfig,
        environment: [String: String] = ProcessInfo.processInfo.environment,
        presentation: TranslationPresentation = .auto
    ) {
        activeTask?.cancel()
        let runID = UUID()
        activeRunID = runID
        activeTask = Task {
            await self.execute(
                runID: runID,
                mode: mode,
                config: config,
                environment: environment,
                presentation: presentation
            )
        }
    }

    public func triggerAndWait(
        mode: TranslationMode,
        config: AppConfig,
        environment: [String: String] = ProcessInfo.processInfo.environment,
        presentation: TranslationPresentation = .auto
    ) async {
        trigger(mode: mode, config: config, environment: environment, presentation: presentation)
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
        environment: [String: String],
        presentation: TranslationPresentation = .auto
    ) async {
        // 1. Pre-flight checks (restore any prior cancelled run's clipboard before aborting)
        guard await textInteractor.hasAccessibilityPermission() else {
            if isActive(runID) {
                await restoreClipboardIfNeeded()
                await hud.showError(Option1Error.missingAccessibilityPermission.hudMessage)
            }
            return
        }

        guard !config.api.resolvedAPIKey(environment: environment).isEmpty else {
            if isActive(runID) {
                await restoreClipboardIfNeeded()
                await hud.showError(Option1Error.missingAPIKey.hudMessage)
            }
            return
        }

        // 2. Focus guard + preserve pre-trigger clipboard (reuse saved snapshot across rapid re-triggers)
        let triggerPID = await textInteractor.frontmostApplicationPID()
        guard isActive(runID), !Task.isCancelled else { return }

        if savedOriginalClipboard == nil {
            let snap = await clipboard.snapshot()
            guard isActive(runID), !Task.isCancelled else { return }
            if savedOriginalClipboard == nil {
                savedOriginalClipboard = snap
            }
        }

        // 3. Selection-first capture (falls back to whole input box)
        guard let captured = await textInteractor.captureSelectionOrWholeBox(),
              !captured.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            if isActive(runID) {
                await restoreClipboardIfNeeded()
                await hud.showError(Option1Error.emptyInput.hudMessage)
            }
            return
        }

        guard isActive(runID), !Task.isCancelled else { return }

        if captured.text.count > Self.maxInputCharacters {
            await restoreClipboardIfNeeded()
            await hud.showError("选中文本过长（超过 \(Self.maxInputCharacters) 字）")
            return
        }

        // 4. Show non-activating progress feedback and call translation API
        let resolvedTarget = config.translation.resolvedTargetLanguage
        await hud.showTranslating(label: "\(resolvedTarget.displayName) · \(mode.hudLabel)")

        let startTime = Date()
        let translated: String
        do {
            translated = try await translator.translate(
                captured.text,
                mode: mode,
                direction: config.translation.direction,
                nativeLanguage: config.translation.nativeLanguage,
                targetLanguage: resolvedTarget,
                config: config.api
            )
        } catch is CancellationError {
            if isActive(runID) {
                await restoreClipboardIfNeeded()
                await hud.hide()
            }
            return
        } catch let error as Option1Error {
            if isActive(runID) {
                await restoreClipboardIfNeeded()
                await hud.showError(error.hudMessage)
            }
            return
        } catch {
            if isActive(runID) {
                await restoreClipboardIfNeeded()
                await hud.showError(Option1Error.networkFailure(error.localizedDescription).hudMessage)
            }
            return
        }

        guard isActive(runID), !Task.isCancelled else { return }

        // 5. Restore the clipboard before presenting a result card
        let shouldShowResultCard = (presentation == .resultCard)
            || (!captured.isEditableTarget && config.translation.showCardOnReadOnly)
        // An explicit preview must skip pasting even without a presenter.
        if shouldShowResultCard, presentation == .resultCard || resultCard != nil {
            await restoreClipboardIfNeeded()
            let elapsed = Date().timeIntervalSince(startTime)
            let trimmedModel = config.api.model.trimmingCharacters(in: .whitespacesAndNewlines)
            let hotkeyDisplay = (presentation == .resultCard) ? config.hotkeys.popup.displayString : config.hotkeys.inPlace.displayString
            let payload = TranslationCardPayload(
                sourceText: captured.text,
                translatedText: translated,
                mode: mode,
                modeLabel: mode.hudLabel,
                hotkeyDisplay: hotkeyDisplay,
                modelName: trimmedModel.isEmpty ? APIConfig.defaultModel : trimmedModel,
                elapsedSeconds: elapsed,
                direction: config.translation.direction,
                nativeLanguage: config.translation.nativeLanguage,
                targetLanguageChoice: config.translation.targetLanguage,
                customTargetLanguage: config.translation.customTargetLanguage,
                resolvedTargetLanguage: resolvedTarget,
                presentation: presentation
            )
            guard isActive(runID) else { return }
            await hud.hide()
            if isActive(runID) {
                await resultCard?.showResult(payload)
            }
            return
        }

        // 6. Editable target: verify user did not switch to a different app while waiting
        let currentPID = await textInteractor.frontmostApplicationPID()
        guard isActive(runID), !Task.isCancelled else { return }
        if let triggerPID, currentPID != triggerPID {
            await restoreClipboardIfNeeded()
            await hud.showError(Option1Error.focusChanged.hudMessage)
            return
        }

        // 7. Write translation, paste in place, restore original clipboard, and hide HUD
        await clipboard.writeString(translated)
        guard isActive(runID), !Task.isCancelled else { return }
        await textInteractor.pasteAndSettle()
        guard isActive(runID), !Task.isCancelled else { return }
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

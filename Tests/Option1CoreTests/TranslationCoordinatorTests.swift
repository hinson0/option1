import Foundation
import Testing
@testable import Option1Core

private actor FakeClipboard: ClipboardManaging {
    var currentValue: String = "ORIGINAL_USER_CLIPBOARD"
    var restoreCount: Int = 0
    var writtenStrings: [String] = []

    func snapshot() async -> any Sendable {
        currentValue
    }

    func writeString(_ value: String) async {
        currentValue = value
        writtenStrings.append(value)
    }

    func copyCapturedText(_ value: String) {
        currentValue = value
    }

    func restore(_ snapshot: any Sendable) async {
        if let saved = snapshot as? String {
            currentValue = saved
        }
        restoreCount += 1
    }
}

private actor FakeTextInteractor: TextInteracting {
    private let clipboardOnCapture: FakeClipboard?
    var accessibilityGranted = true
    var currentPID: Int32? = 100
    var capturedResult: CapturedText? = CapturedText(text: "你好世界", fromSelection: false)
    var pasteCount = 0

    init(clipboardOnCapture: FakeClipboard? = nil) {
        self.clipboardOnCapture = clipboardOnCapture
    }

    func setPID(_ pid: Int32?) {
        currentPID = pid
    }

    func hasAccessibilityPermission() async -> Bool {
        accessibilityGranted
    }

    func frontmostApplicationPID() async -> Int32? {
        currentPID
    }

    func captureSelectionOrWholeBox() async -> CapturedText? {
        let captured = capturedResult
        if let captured {
            await clipboardOnCapture?.copyCapturedText(captured.text)
        }
        return captured
    }

    func pasteAndSettle() async {
        pasteCount += 1
    }
}

private actor FakeHUD: HUDPresenting {
    enum Event: Equatable, Sendable {
        case translating(String)
        case error(String)
        case hidden
    }

    var events: [Event] = []

    func showTranslating(label: String) async {
        events.append(.translating(label))
    }

    func showError(_ message: String) async {
        events.append(.error(message))
    }

    func hide() async {
        events.append(.hidden)
    }
}

private actor FakeResultCard: ResultCardPresenting {
    var shownPayloads: [TranslationCardPayload] = []
    var hideCount: Int = 0

    func showResult(_ payload: TranslationCardPayload) async {
        shownPayloads.append(payload)
    }

    func hide() async {
        hideCount += 1
    }
}

private actor FakeTranslator: Translator {
    var calls: [(text: String, mode: TranslationMode, direction: TranslationDirection, nativeLanguage: TranslationLanguage, targetLanguage: ResolvedTargetLanguage)] = []
    var handler: @Sendable (String, TranslationMode) async throws -> String

    init(handler: @escaping @Sendable (String, TranslationMode) async throws -> String) {
        self.handler = handler
    }

    func translate(
        _ text: String,
        mode: TranslationMode,
        direction: TranslationDirection,
        nativeLanguage: TranslationLanguage,
        targetLanguage: ResolvedTargetLanguage,
        config: APIConfig
    ) async throws -> String {
        calls.append((text, mode, direction, nativeLanguage, targetLanguage))
        return try await handler(text, mode)
    }
}

private func testConfig(apiKey: String = "sk-test") -> AppConfig {
    AppConfig(
        api: APIConfig(apiKey: apiKey, baseURL: APIConfig.defaultBaseURL, model: APIConfig.defaultModel),
        persona: .default,
        hotkeys: .default
    )
}

@Suite("TranslationCoordinatorTests")
struct TranslationCoordinatorTests {
    @Test("Translates captured selection, pastes English, hides HUD, and restores original clipboard")
    func selectionSuccessFlow() async {
        let clipboard = FakeClipboard()
        let interactor = FakeTextInteractor()
        let hud = FakeHUD()
        let translator = FakeTranslator { text, _ in
            "Translated: \(text)"
        }
        await interactor.setCaptured(CapturedText(text: "选中这段", fromSelection: true))

        let coordinator = TranslationCoordinator(
            textInteractor: interactor,
            clipboard: clipboard,
            translator: translator,
            hud: hud
        )

        await coordinator.triggerAndWait(mode: .colloquial(), config: testConfig(), environment: [:])

        #expect(await clipboard.writtenStrings == ["Translated: 选中这段"])
        #expect(await interactor.pasteCount == 1)
        #expect(await clipboard.currentValue == "ORIGINAL_USER_CLIPBOARD")
        #expect(await clipboard.restoreCount == 1)
        #expect(await hud.events == [.translating("英语 · 口语"), .hidden])
    }

    @Test("Falls back to whole-box capture and translates with persona mode")
    func wholeBoxPersonaFlow() async {
        let clipboard = FakeClipboard()
        let interactor = FakeTextInteractor()
        let hud = FakeHUD()
        let translator = FakeTranslator { _, mode in
            "Result for \(mode.hudLabel)"
        }
        await interactor.setCaptured(CapturedText(text: "这个接口超时了", fromSelection: false))

        let coordinator = TranslationCoordinator(
            textInteractor: interactor,
            clipboard: clipboard,
            translator: translator,
            hud: hud
        )
        let csMode = TranslationMode.persona(label: "计算机", instruction: PersonaPreset.computerScience.instruction)

        await coordinator.triggerAndWait(mode: csMode, config: testConfig(), environment: [:])

        #expect(await clipboard.writtenStrings == ["Result for 计算机"])
        #expect(await interactor.pasteCount == 1)
        #expect(await clipboard.currentValue == "ORIGINAL_USER_CLIPBOARD")
        #expect(await hud.events == [.translating("英语 · 计算机"), .hidden])
    }

    @Test("Aborts without calling API when input is empty or whitespace and restores clipboard")
    func emptyInputAbortsCleanly() async {
        let clipboard = FakeClipboard()
        let interactor = FakeTextInteractor()
        let hud = FakeHUD()
        let translator = FakeTranslator { _, _ in "Should not run" }
        await interactor.setCaptured(CapturedText(text: "   \n  ", fromSelection: false))

        let coordinator = TranslationCoordinator(
            textInteractor: interactor,
            clipboard: clipboard,
            translator: translator,
            hud: hud
        )

        await coordinator.triggerAndWait(mode: .colloquial(), config: testConfig(), environment: [:])

        #expect(await translator.calls.isEmpty)
        #expect(await interactor.pasteCount == 0)
        #expect(await clipboard.currentValue == "ORIGINAL_USER_CLIPBOARD")
        #expect(await clipboard.restoreCount == 1)
        #expect(await hud.events == [.error(Option1Error.emptyInput.hudMessage)])
    }

    @Test("Skips pasting and restores clipboard when frontmost app changes mid-translation")
    func focusChangedAbortsPaste() async {
        let clipboard = FakeClipboard()
        let interactor = FakeTextInteractor()
        let hud = FakeHUD()
        let translator = FakeTranslator { _, _ in
            await interactor.setPID(202)
            return "Hello from old window"
        }

        let coordinator = TranslationCoordinator(
            textInteractor: interactor,
            clipboard: clipboard,
            translator: translator,
            hud: hud
        )

        await coordinator.triggerAndWait(mode: .colloquial(), config: testConfig(), environment: [:])

        #expect(await interactor.pasteCount == 0)
        #expect(await clipboard.writtenStrings.isEmpty)
        #expect(await clipboard.currentValue == "ORIGINAL_USER_CLIPBOARD")
        #expect(await clipboard.restoreCount == 1)
        #expect(await hud.events == [.translating("英语 · 口语"), .error(Option1Error.focusChanged.hudMessage)])
    }

    @Test("Leaves user input intact, restores clipboard, and shows HUD error on API failure")
    func apiFailureRestoresClipboard() async {
        let clipboard = FakeClipboard()
        let interactor = FakeTextInteractor()
        let hud = FakeHUD()
        let translator = FakeTranslator { _, _ in
            throw Option1Error.apiError(statusCode: 429, message: "Rate limited")
        }

        let coordinator = TranslationCoordinator(
            textInteractor: interactor,
            clipboard: clipboard,
            translator: translator,
            hud: hud
        )

        await coordinator.triggerAndWait(mode: .colloquial(), config: testConfig(), environment: [:])

        #expect(await interactor.pasteCount == 0)
        #expect(await clipboard.currentValue == "ORIGINAL_USER_CLIPBOARD")
        #expect(await clipboard.restoreCount == 1)
        #expect(await hud.events == [.translating("英语 · 口语"), .error("翻译接口错误 (429)")])
    }

    @Test("Rapid re-trigger cancels first in-flight translation and only pastes latest result")
    func rapidRetriggerCancelsStaleRun() async {
        let clipboard = FakeClipboard()
        let interactor = FakeTextInteractor()
        let hud = FakeHUD()
        let gate = AsyncGate()

        let translator = FakeTranslator { _, mode in
            if case .colloquial = mode {
                await gate.signalStarted()
                try await Task.sleep(for: .seconds(5))
                return "STALE_RESULT"
            }
            return "LATEST_RESULT"
        }

        let coordinator = TranslationCoordinator(
            textInteractor: interactor,
            clipboard: clipboard,
            translator: translator,
            hud: hud
        )

        await coordinator.trigger(mode: .colloquial(), config: testConfig(), environment: [:])
        await gate.waitUntilStarted()

        let csMode = TranslationMode.persona(label: "计算机", instruction: PersonaPreset.computerScience.instruction)
        await coordinator.triggerAndWait(mode: csMode, config: testConfig(), environment: [:])

        #expect(await clipboard.writtenStrings == ["LATEST_RESULT"])
        #expect(await interactor.pasteCount == 1)
        #expect(await clipboard.currentValue == "ORIGINAL_USER_CLIPBOARD")
    }

    @Test("Read-only selection shows floating result card without pasting or polluting clipboard")
    func readOnlySelectionShowsResultCard() async {
        let clipboard = FakeClipboard()
        let interactor = FakeTextInteractor()
        let hud = FakeHUD()
        let card = FakeResultCard()
        let translator = FakeTranslator { _, _ in
            "这个方案把配置和状态解耦得很干净。"
        }
        await interactor.setCaptured(
            CapturedText(text: "This cleanly decouples config from state.", fromSelection: true, isEditableTarget: false)
        )

        let coordinator = TranslationCoordinator(
            textInteractor: interactor,
            clipboard: clipboard,
            translator: translator,
            hud: hud,
            resultCard: card
        )

        var cfg = testConfig()
        cfg.translation = TranslationBehaviorConfig(direction: .auto, showCardOnReadOnly: true)
        cfg.persona.inPlaceSelection = .preset(.formal)
        await coordinator.triggerAndWait(mode: cfg.persona.resolvedInPlaceMode, config: cfg, environment: [:])

        #expect(await interactor.pasteCount == 0)
        #expect(await clipboard.writtenStrings.isEmpty)
        #expect(await clipboard.currentValue == "ORIGINAL_USER_CLIPBOARD")
        #expect(await clipboard.restoreCount == 1)
        #expect(await hud.events == [.translating("英语 · 书面"), .hidden])

        let payloads = await card.shownPayloads
        #expect(payloads.count == 1)
        #expect(payloads.first?.sourceText == "This cleanly decouples config from state.")
        #expect(payloads.first?.translatedText == "这个方案把配置和状态解耦得很干净。")
        #expect(payloads.first?.modeLabel == "书面")
        #expect(payloads.first?.hotkeyDisplay == "⌥1")
        #expect(payloads.first?.presentation == .auto)
        #expect(await translator.calls.first?.direction == .auto)
    }

    @Test("Editable selection preview restores the clipboard and shows the popup card without pasting")
    func editableSelectionShowsPreviewCard() async {
        let clipboard = FakeClipboard()
        let interactor = FakeTextInteractor(clipboardOnCapture: clipboard)
        let hud = FakeHUD()
        let card = FakeResultCard()
        let translator = FakeTranslator { text, _ in "Translated: \(text)" }
        await interactor.setCaptured(CapturedText(text: "选中这段", fromSelection: true, isEditableTarget: true))

        let coordinator = TranslationCoordinator(
            textInteractor: interactor,
            clipboard: clipboard,
            translator: translator,
            hud: hud,
            resultCard: card
        )

        let cfg = testConfig()
        await coordinator.triggerAndWait(mode: cfg.persona.resolvedPopupMode, config: cfg, environment: [:], presentation: .resultCard)

        #expect(await clipboard.currentValue == "ORIGINAL_USER_CLIPBOARD")
        #expect(await clipboard.restoreCount == 1)
        #expect(await clipboard.writtenStrings.isEmpty)
        #expect(await interactor.pasteCount == 0)
        #expect(await hud.events == [.translating("英语 · 书面"), .hidden])

        let payloads = await card.shownPayloads
        #expect(payloads.count == 1)
        #expect(payloads.first?.sourceText == "选中这段")
        #expect(payloads.first?.translatedText == "Translated: 选中这段")
        #expect(payloads.first?.presentation == .resultCard)
        #expect(payloads.first?.hotkeyDisplay == "⌥2")
    }

    @Test("Whole-box and read-only previews show cards with automatic read-only cards disabled", arguments: [
        CapturedText(text: "整框文本", fromSelection: false, isEditableTarget: true),
        CapturedText(text: "只读选区", fromSelection: true, isEditableTarget: false)
    ])
    func forcedPreviewIgnoresReadOnlyCardSetting(captured: CapturedText) async {
        let clipboard = FakeClipboard()
        let interactor = FakeTextInteractor()
        let hud = FakeHUD()
        let card = FakeResultCard()
        let translator = FakeTranslator { _, _ in "Preview" }
        await interactor.setCaptured(captured)

        let coordinator = TranslationCoordinator(
            textInteractor: interactor,
            clipboard: clipboard,
            translator: translator,
            hud: hud,
            resultCard: card
        )

        var config = testConfig()
        config.translation.showCardOnReadOnly = false
        config.hotkeys.popup = HotkeyBinding(keyCode: 20, modifiers: [.control])
        let mode = TranslationMode.persona(label: "计算机", instruction: PersonaPreset.computerScience.instruction)
        await coordinator.triggerAndWait(mode: mode, config: config, environment: [:], presentation: .resultCard)

        let payloads = await card.shownPayloads
        #expect(payloads.count == 1)
        #expect(payloads.first?.sourceText == captured.text)
        #expect(payloads.first?.mode == mode)
        #expect(payloads.first?.presentation == .resultCard)
        #expect(payloads.first?.hotkeyDisplay == "⌃3")
        #expect(await clipboard.writtenStrings.isEmpty)
        #expect(await interactor.pasteCount == 0)
    }

    @Test("Preview shows the card even when focus changes during translation")
    func focusChangedStillShowsPreviewCard() async {
        let clipboard = FakeClipboard()
        let interactor = FakeTextInteractor()
        let hud = FakeHUD()
        let card = FakeResultCard()
        let translator = FakeTranslator { _, _ in
            await interactor.setPID(202)
            return "Hello from old window"
        }

        let coordinator = TranslationCoordinator(
            textInteractor: interactor,
            clipboard: clipboard,
            translator: translator,
            hud: hud,
            resultCard: card
        )

        await coordinator.triggerAndWait(mode: .colloquial(), config: testConfig(), environment: [:], presentation: .resultCard)

        let payloads = await card.shownPayloads
        #expect(payloads.count == 1)
        #expect(payloads.first?.translatedText == "Hello from old window")
        #expect(payloads.first?.presentation == .resultCard)
        #expect(await clipboard.writtenStrings.isEmpty)
        #expect(await interactor.pasteCount == 0)
        #expect(await hud.events == [.translating("英语 · 口语"), .hidden])
    }

    @Test("Preview preserves the clipboard and does not paste when no card presenter is available")
    func previewWithoutPresenterDoesNotPaste() async {
        let clipboard = FakeClipboard()
        let interactor = FakeTextInteractor(clipboardOnCapture: clipboard)
        let hud = FakeHUD()
        let coordinator = TranslationCoordinator(
            textInteractor: interactor,
            clipboard: clipboard,
            translator: FakeTranslator { _, _ in "Preview" },
            hud: hud
        )

        await coordinator.triggerAndWait(mode: .colloquial(), config: testConfig(), environment: [:], presentation: .resultCard)

        #expect(await clipboard.currentValue == "ORIGINAL_USER_CLIPBOARD")
        #expect(await clipboard.writtenStrings.isEmpty)
        #expect(await interactor.pasteCount == 0)
        #expect(await hud.events == [.translating("英语 · 口语"), .hidden])
    }

    @Test("Read-only rapid re-trigger cancels stale request and presents only latest floating card")
    func readOnlyRapidRetriggerCancelsStaleCard() async {
        let clipboard = FakeClipboard()
        let interactor = FakeTextInteractor()
        let hud = FakeHUD()
        let card = FakeResultCard()
        let gate = AsyncGate()

        await interactor.setCaptured(
            CapturedText(text: "Hello world", fromSelection: true, isEditableTarget: false)
        )

        let translator = FakeTranslator { _, mode in
            if case .colloquial = mode {
                await gate.signalStarted()
                try await Task.sleep(for: .seconds(5))
                return "STALE_CARD"
            }
            return "LATEST_CARD"
        }

        let coordinator = TranslationCoordinator(
            textInteractor: interactor,
            clipboard: clipboard,
            translator: translator,
            hud: hud,
            resultCard: card
        )

        await coordinator.trigger(mode: .colloquial(), config: testConfig(), environment: [:])
        await gate.waitUntilStarted()

        let csMode = TranslationMode.persona(label: "计算机", instruction: PersonaPreset.computerScience.instruction)
        await coordinator.triggerAndWait(mode: csMode, config: testConfig(), environment: [:])

        let payloads = await card.shownPayloads
        #expect(payloads.count == 1)
        #expect(payloads.first?.translatedText == "LATEST_CARD")
        #expect(payloads.first?.hotkeyDisplay == "⌥1")
        #expect(await interactor.pasteCount == 0)
        #expect(await clipboard.currentValue == "ORIGINAL_USER_CLIPBOARD")
    }

    @Test("Read-only empty capture aborts with error and never opens an empty card")
    func readOnlyEmptyAbortsWithoutCard() async {
        let clipboard = FakeClipboard()
        let interactor = FakeTextInteractor()
        let hud = FakeHUD()
        let card = FakeResultCard()
        let translator = FakeTranslator { _, _ in "Should not run" }
        await interactor.setCaptured(nil)

        let coordinator = TranslationCoordinator(
            textInteractor: interactor,
            clipboard: clipboard,
            translator: translator,
            hud: hud,
            resultCard: card
        )

        await coordinator.triggerAndWait(mode: .colloquial(), config: testConfig(), environment: [:])

        #expect(await card.shownPayloads.isEmpty)
        #expect(await translator.calls.isEmpty)
        #expect(await clipboard.currentValue == "ORIGINAL_USER_CLIPBOARD")
        #expect(await hud.events == [.error(Option1Error.emptyInput.hudMessage)])
    }

    @Test("Read-only target falls back to paste when showCardOnReadOnly is disabled")
    func readOnlyDisabledCardFallsBackToPaste() async {
        let clipboard = FakeClipboard()
        let interactor = FakeTextInteractor()
        let hud = FakeHUD()
        let card = FakeResultCard()
        let translator = FakeTranslator { _, _ in "Pasted anyway" }
        await interactor.setCaptured(
            CapturedText(text: "你好", fromSelection: true, isEditableTarget: false)
        )

        let coordinator = TranslationCoordinator(
            textInteractor: interactor,
            clipboard: clipboard,
            translator: translator,
            hud: hud,
            resultCard: card
        )

        var cfg = testConfig()
        cfg.translation.showCardOnReadOnly = false
        await coordinator.triggerAndWait(mode: .colloquial(), config: cfg, environment: [:])

        #expect(await card.shownPayloads.isEmpty)
        #expect(await interactor.pasteCount == 1)
        #expect(await clipboard.writtenStrings == ["Pasted anyway"])
        #expect(await clipboard.currentValue == "ORIGINAL_USER_CLIPBOARD")
    }

    @Test("Passes selected Cantonese target language to HUD, translator, and floating card payload")
    func cantoneseTargetFlowsEndToEnd() async {
        let clipboard = FakeClipboard()
        let interactor = FakeTextInteractor()
        let hud = FakeHUD()
        let card = FakeResultCard()
        let translator = FakeTranslator { _, _ in "呢个需求改完我即刻发畀你。" }
        await interactor.setCaptured(CapturedText(text: "这个需求改完我马上发你", fromSelection: true, isEditableTarget: true))

        let coordinator = TranslationCoordinator(
            textInteractor: interactor,
            clipboard: clipboard,
            translator: translator,
            hud: hud,
            resultCard: card
        )

        var cfg = testConfig()
        cfg.translation.targetLanguage = .preset(.cantonese)
        await coordinator.triggerAndWait(mode: cfg.persona.resolvedPopupMode, config: cfg, environment: [:], presentation: .resultCard)

        #expect(await hud.events == [.translating("粤语 · 书面"), .hidden])
        let call = await translator.calls.first
        #expect(call?.nativeLanguage == .simplifiedChinese)
        #expect(call?.targetLanguage.preset == .cantonese)

        let payload = await card.shownPayloads.first
        #expect(payload?.targetLanguageChoice == .preset(.cantonese))
        #expect(payload?.resolvedTargetLanguage.displayName == "粤语")
    }
}

private extension FakeTextInteractor {
    func setCaptured(_ value: CapturedText?) {
        capturedResult = value
    }
}

private actor AsyncGate {
    private var started = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    func signalStarted() {
        started = true
        for waiter in waiters {
            waiter.resume()
        }
        waiters.removeAll()
    }

    func waitUntilStarted() async {
        if started { return }
        await withCheckedContinuation { cont in
            waiters.append(cont)
        }
    }
}

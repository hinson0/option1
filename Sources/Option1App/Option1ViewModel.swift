import AppKit
import SwiftUI
import Option1Core

enum MainSidebarTab: String, CaseIterable, Identifiable {
    case quickTranslate
    case languages
    case prompts
    case model
    case general

    var id: String { rawValue }

    var title: String {
        switch self {
        case .quickTranslate: "快捷翻译"
        case .languages: "翻译语言"
        case .prompts: "提示词"
        case .model: "大模型"
        case .general: "通用与外观"
        }
    }

    var symbolName: String {
        switch self {
        case .quickTranslate: "keyboard"
        case .languages: "globe"
        case .prompts: "sparkles"
        case .model: "brain"
        case .general: "gearshape"
        }
    }
}

enum ModelProviderPreset: String, CaseIterable, Identifiable {
    case deepseek
    case openai
    case custom

    var id: String { rawValue }

    var title: String {
        switch self {
        case .deepseek: "DeepSeek"
        case .openai: "OpenAI"
        case .custom: "自定义兼容"
        }
    }

    var defaultBaseURL: String {
        switch self {
        case .deepseek: "https://api.deepseek.com/v1"
        case .openai: "https://api.openai.com/v1"
        case .custom: "http://localhost:11434/v1"
        }
    }

    var defaultModel: String {
        switch self {
        case .deepseek: "deepseek-chat"
        case .openai: "gpt-4o-mini"
        case .custom: "qwen2.5:14b"
        }
    }
}

extension ActivePersonaSelection {
    static let styles = PersonaPreset.allCases.map(Self.preset) + [.custom]

    var styleLabel: String {
        switch self {
        case .preset(let preset): preset.displayName
        case .custom: "自定义"
        }
    }
}

@MainActor
final class Option1ViewModel: ObservableObject {
    enum ConnectionStatus: Equatable {
        case idle
        case testing
        case success(String)
        case failure(String)
    }

    enum PreviewDemoScene: Equatable {
        case editable
        case readOnly
        case popup
    }

    enum PreviewDemoPhase: Equatable {
        case ready
        case translating
        case done
    }

    @Published var selectedTab: MainSidebarTab = .quickTranslate
    @Published var hoveredTab: MainSidebarTab?
    @Published var hoveredHotkeySlot: HotkeySlot?
    @Published var previewDemoScene: PreviewDemoScene = .editable
    @Published var previewDemoPhase: PreviewDemoPhase = .ready
    @Published var revealAPIKey: Bool = false
    @Published var config: AppConfig
    @Published var editingSelection: ActivePersonaSelection
    @Published var customTargetLanguageDraft: String
    @Published var accessibilityTrusted: Bool = false
    @Published var launchAtLogin: Bool = false
    @Published var recordingSlot: HotkeySlot?
    @Published var hotkeyError: String?
    @Published var generalError: String?
    @Published var connectionStatus: ConnectionStatus = .idle
    @Published var updateStatus: AppUpdateStatus = .idle

    var onConfigApplied: ((AppConfig) -> Void)?

    private let configStore: ConfigStore
    private let hotkeyManager: HotkeyManager
    private let launchAtLoginManager: LaunchAtLoginManager
    private let translationClient: TranslationClient
    private let onQuit: @MainActor () -> Void
    private lazy var appUpdater = AppUpdater(
        onStatusChange: { [weak self] newStatus in
            self?.updateStatus = newStatus
        },
        onRequestTerminate: { [weak self] in
            self?.onQuit()
        }
    )
    private var keyMonitor: Any?
    private var connectionTestTask: Task<Void, Never>?
    private var previewDemoTask: Task<Void, Never>?
    private var accessibilityMonitor: AccessibilityPermissionMonitor?

    init(
        configStore: ConfigStore,
        hotkeyManager: HotkeyManager,
        launchAtLoginManager: LaunchAtLoginManager,
        translationClient: TranslationClient,
        onQuit: @escaping @MainActor () -> Void
    ) {
        self.configStore = configStore
        self.hotkeyManager = hotkeyManager
        self.launchAtLoginManager = launchAtLoginManager
        self.translationClient = translationClient
        self.onQuit = onQuit
        let config = configStore.load()
        self.config = config
        self.editingSelection = config.persona.inPlaceSelection
        self.customTargetLanguageDraft = config.translation.customTargetLanguage
        refreshSystemState()

        let monitor = AccessibilityPermissionMonitor(
            isTrusted: accessibilityTrusted,
            onAppDidBecomeActive: { [weak self] in
                self?.refreshSystemState()
            },
            onAccessibilityCheck: { [weak self] in
                self?.refreshAccessibilityStatus()
            }
        )
        self.accessibilityMonitor = monitor
        monitor.start()
    }

    var hasEffectiveAPIKey: Bool {
        !config.api.resolvedAPIKey().isEmpty
    }

    var usingEnvAPIKey: Bool {
        config.api.apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && hasEffectiveAPIKey
    }

    var activeProviderPreset: ModelProviderPreset {
        guard let host = URL(string: config.api.baseURL.trimmingCharacters(in: .whitespacesAndNewlines))?.host?.lowercased() else {
            return .custom
        }
        if host == "api.deepseek.com" || host == "deepseek.com" || host.hasSuffix(".deepseek.com") {
            return .deepseek
        }
        if host == "api.openai.com" || host == "openai.com" || host.hasSuffix(".openai.com") {
            return .openai
        }
        return .custom
    }

    var effectiveModelName: String {
        let trimmed = config.api.model.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? APIConfig.defaultModel : trimmed
    }

    var inPlaceStyleLabel: String { config.persona.inPlaceSelection.styleLabel }
    var popupStyleLabel: String { config.persona.popupSelection.styleLabel }
    var editingStyleLabel: String { editingSelection.styleLabel }

    var resolvedTargetLanguage: ResolvedTargetLanguage {
        config.translation.resolvedTargetLanguage
    }

    var targetLanguageLabel: String {
        resolvedTargetLanguage.displayName
    }

    var menuBarLanguageShortLabel: String? {
        guard config.ui.showMenuBarLanguageBadge, !resolvedTargetLanguage.isEnglish else {
            return nil
        }
        return resolvedTargetLanguage.shortLabel
    }

    var editingPromptText: String { config.persona.editorText(for: editingSelection) }
    var canResetEditingPrompt: Bool { config.persona.canResetPrompt(for: editingSelection) }

    var currentVersionDisplay: String {
        appUpdater.currentVersionDisplay
    }

    var availableUpdateRelease: AppReleaseInfo? {
        updateStatus.availableRelease
    }

    var hasAvailableUpdate: Bool {
        availableUpdateRelease != nil
    }

    func startUpdateMonitoring() {
        appUpdater.startScheduledChecks(
            policyProvider: { [weak self] in
                guard let self else { return (false, nil, nil) }
                let update = self.config.update
                return (update.autoCheckEnabled, update.lastCheckDate, update.lastAttemptDate)
            },
            onAutoAttempt: { [weak self] attemptedAt in
                self?.recordUpdateAttemptDate(attemptedAt)
            },
            onCheckSucceeded: { [weak self] checkedAt in
                self?.recordUpdateCheckDate(checkedAt)
            }
        )
    }

    func updateAutoCheckEnabled(_ enabled: Bool) {
        config.update.autoCheckEnabled = enabled
        persistConfig()
        if enabled {
            startUpdateMonitoring()
        } else {
            appUpdater.stopScheduledChecks()
        }
    }

    func checkForUpdatesManually() {
        appUpdater.checkForUpdates(userInitiated: true) { [weak self] checkedAt in
            self?.recordUpdateCheckDate(checkedAt)
        }
    }

    func installAvailableUpdate() {
        guard let release = availableUpdateRelease else { return }
        appUpdater.installUpdate(release)
    }

    func openUpdateReleasePage(_ url: URL? = nil) {
        appUpdater.openReleasePage(url)
    }

    private func recordUpdateCheckDate(_ date: Date) {
        config.update.lastCheckDate = date
        persistConfig()
    }

    private func recordUpdateAttemptDate(_ date: Date) {
        config.update.lastAttemptDate = date
        persistConfig()
    }

    func selectTab(_ tab: MainSidebarTab) {
        endRecording()
        if tab != .model {
            revealAPIKey = false
        }
        selectedTab = tab
    }

    func refreshAccessibilityStatus() {
        let trusted = SystemTextInteractor.isAccessibilityTrusted()
        if accessibilityTrusted != trusted {
            accessibilityTrusted = trusted
        }
        accessibilityMonitor?.updateTrust(trusted)
    }

    func refreshSystemState() {
        refreshAccessibilityStatus()
        launchAtLogin = launchAtLoginManager.isEnabled
    }

    func setMainWindowVisible(_ visible: Bool) {
        if visible {
            refreshAccessibilityStatus()
        }
        accessibilityMonitor?.setMainWindowVisible(visible)
    }

    func stopMonitoring() {
        accessibilityMonitor?.stop()
    }

    func selectInPlaceStyle(_ selection: ActivePersonaSelection) {
        config.persona.inPlaceSelection = selection
        persistConfig()
    }

    func selectPopupStyle(_ selection: ActivePersonaSelection) {
        config.persona.popupSelection = selection
        persistConfig()
    }

    func selectEditingStyle(_ selection: ActivePersonaSelection) {
        editingSelection = selection
    }

    func updateEditingPromptText(_ text: String) {
        config.persona.setEditorText(text, for: editingSelection)
        persistConfig()
    }

    func resetEditingPrompt() {
        config.persona.resetPrompt(for: editingSelection)
        persistConfig()
    }

    func selectTargetLanguage(_ choice: TargetLanguageChoice) {
        config.translation.targetLanguage = choice
        persistConfig()
    }

    func updateCustomTargetLanguageDraft(_ value: String) {
        if customTargetLanguageDraft != value {
            customTargetLanguageDraft = value
        }
        updateCustomTargetLanguage(value)
    }

    func commitCustomTargetLanguageDraft() {
        updateCustomTargetLanguage(customTargetLanguageDraft)
        let normalized = config.translation.customTargetLanguage
        if customTargetLanguageDraft != normalized {
            customTargetLanguageDraft = normalized
        }
    }

    func updateCustomTargetLanguage(_ value: String) {
        let sanitized = ResolvedTargetLanguage.sanitizeCustomName(value)
        guard config.translation.customTargetLanguage != sanitized else { return }
        config.translation.customTargetLanguage = sanitized
        persistConfig()
    }

    func updateNativeLanguage(_ language: TranslationLanguage) {
        config.translation.updateNativeLanguage(language)
        persistConfig()
    }

    func updateDirection(_ direction: TranslationDirection) {
        config.translation.direction = direction
        persistConfig()
    }

    func updateShowCardOnReadOnly(_ enabled: Bool) {
        config.translation.showCardOnReadOnly = enabled
        persistConfig()
    }

    func updateShowMenuBarLanguageBadge(_ enabled: Bool) {
        config.ui.showMenuBarLanguageBadge = enabled
        persistConfig()
    }

    func updateAppearance(_ appearance: AppAppearance) {
        config.ui.appearance = appearance
        Option1Theme.applyApplicationAppearance(appearance)
        persistConfig()
    }

    func updateMenuBarClickAction(_ action: MenuBarClickAction) {
        config.ui.menuBarClickAction = action
        persistConfig()
    }

    func updateHUDPosition(_ position: HUDPosition) {
        config.ui.hudPosition = position
        persistConfig()
    }

    func applyProviderPreset(_ preset: ModelProviderPreset) {
        connectionTestTask?.cancel()
        config.api.baseURL = preset.defaultBaseURL
        config.api.model = preset.defaultModel
        connectionStatus = .idle
        persistConfig()
    }

    func updateAPIKey(_ value: String) {
        connectionTestTask?.cancel()
        config.api.apiKey = value
        connectionStatus = .idle
        persistConfig()
    }

    func updateBaseURL(_ value: String) {
        connectionTestTask?.cancel()
        config.api.baseURL = value
        connectionStatus = .idle
        persistConfig()
    }

    func updateModel(_ value: String) {
        connectionTestTask?.cancel()
        config.api.model = value
        connectionStatus = .idle
        persistConfig()
    }

    func toggleRecording(_ slot: HotkeySlot) {
        if recordingSlot == slot {
            endRecording()
        } else {
            beginRecording(slot)
        }
    }

    func beginRecording(_ slot: HotkeySlot) {
        removeKeyMonitor()
        hotkeyError = nil
        recordingSlot = slot
        hotkeyManager.suspend()

        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            if event.keyCode == 53 { // Esc cancels recording
                Task { @MainActor in self.endRecording() }
                return nil
            }
            let modifiers = Self.hotkeyModifiers(from: event.modifierFlags)
            let captured = HotkeyBinding(keyCode: UInt32(event.keyCode), modifiers: modifiers)
            Task { @MainActor in self.commitShortcut(captured, for: slot) }
            return nil
        }
    }

    func endRecording() {
        removeKeyMonitor()
        guard recordingSlot != nil else { return }
        recordingSlot = nil
        hotkeyManager.resume()
    }

    func commitShortcut(_ binding: HotkeyBinding, for slot: HotkeySlot) {
        endRecording()
        updateHotkey(binding, for: slot, failureMessage: "快捷键注册失败")
    }

    func resetHotkey(for slot: HotkeySlot) {
        endRecording()
        let defaultBinding = HotkeyConfig.default[keyPath: slot.bindingKeyPath]
        updateHotkey(defaultBinding, for: slot, failureMessage: "恢复默认快捷键失败")
    }

    private func updateHotkey(_ binding: HotkeyBinding, for slot: HotkeySlot, failureMessage: String) {
        let otherBindings = HotkeySlot.allCases
            .filter { $0 != slot }
            .map { config.hotkeys[keyPath: $0.bindingKeyPath] }
        if let validationError = binding.validate(against: otherBindings) {
            hotkeyError = validationError.message
            return
        }

        var updated = config.hotkeys
        updated[keyPath: slot.bindingKeyPath] = binding

        do {
            try hotkeyManager.apply(updated)
            config.hotkeys = updated
            hotkeyError = nil
            persistConfig()
        } catch let error as Option1Error {
            hotkeyError = error.hudMessage
        } catch {
            hotkeyError = failureMessage
        }
    }

    func toggleLaunchAtLogin(_ enabled: Bool) {
        let execPath = Bundle.main.executablePath ?? ProcessInfo.processInfo.arguments.first ?? ""
        guard !execPath.isEmpty else {
            generalError = "无法获取应用路径"
            launchAtLogin = launchAtLoginManager.isEnabled
            return
        }
        do {
            try launchAtLoginManager.setEnabled(enabled, executablePath: execPath)
            launchAtLogin = launchAtLoginManager.isEnabled
            generalError = nil
        } catch {
            generalError = "设置开机自启失败：\(error.localizedDescription)"
            launchAtLogin = launchAtLoginManager.isEnabled
        }
    }

    func testConnection() {
        connectionTestTask?.cancel()
        connectionStatus = .testing
        let snapshotAPI = config.api
        let direction = config.translation.direction
        let nativeLanguage = config.translation.nativeLanguage
        let targetLanguage = config.translation.resolvedTargetLanguage
        let sampleInput = nativeLanguage == .english ? "Hello, connection test" : "你好，连接测试"
        let client = translationClient
        connectionTestTask = Task { [weak self] in
            let start = Date()
            do {
                let output = try await client.translate(
                    sampleInput,
                    mode: .colloquial(),
                    direction: direction,
                    nativeLanguage: nativeLanguage,
                    targetLanguage: targetLanguage,
                    config: snapshotAPI
                )
                guard !Task.isCancelled else { return }
                let elapsed = Date().timeIntervalSince(start)
                let elapsedStr = String(format: "%.1fs", elapsed)
                self?.connectionStatus = .success("可用 (\(elapsedStr))：\(output)")
            } catch is CancellationError {
                return
            } catch let error as Option1Error {
                guard !Task.isCancelled else { return }
                self?.connectionStatus = .failure(error.hudMessage)
            } catch {
                guard !Task.isCancelled else { return }
                self?.connectionStatus = .failure(error.localizedDescription)
            }
        }
    }

    func requestAccessibilityPermission() {
        let trusted = SystemTextInteractor.isAccessibilityTrusted()
        if accessibilityTrusted != trusted {
            accessibilityTrusted = trusted
        }

        let action = accessibilityMonitor?.decideRequestAction(currentTrusted: trusted)
            ?? (trusted ? .alreadyTrusted : .promptAndOpenSettings)

        switch action {
        case .alreadyTrusted:
            return
        case .promptAndOpenSettings:
            SystemTextInteractor.promptAccessibilityPermission()
            SystemTextInteractor.openAccessibilitySettings()
        case .openSettingsOnly:
            SystemTextInteractor.openAccessibilitySettings()
        }
    }

    func mode(for selection: ActivePersonaSelection) -> TranslationMode {
        config.persona.resolvedMode(for: selection)
    }

    func triggerPreviewDemo(scene: PreviewDemoScene) {
        previewDemoTask?.cancel()
        previewDemoScene = scene
        previewDemoPhase = .translating
        previewDemoTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(700))
            guard !Task.isCancelled, let self, self.previewDemoScene == scene else { return }
            self.previewDemoPhase = .done
        }
    }

    func quit() {
        onQuit()
    }

    private func removeKeyMonitor() {
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
    }

    private static func hotkeyModifiers(from flags: NSEvent.ModifierFlags) -> HotkeyModifiers {
        var result: HotkeyModifiers = []
        if flags.contains(.command) { result.insert(.command) }
        if flags.contains(.option)  { result.insert(.option) }
        if flags.contains(.control) { result.insert(.control) }
        if flags.contains(.shift)   { result.insert(.shift) }
        return result
    }

    private func persistConfig() {
        do {
            try configStore.save(config)
            generalError = nil
        } catch {
            generalError = "保存配置失败：\(error.localizedDescription)"
        }
        onConfigApplied?(config)
    }
}

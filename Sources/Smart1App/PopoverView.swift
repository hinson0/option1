import AppKit
import SwiftUI
import Smart1Core

@MainActor
final class Smart1ViewModel: ObservableObject {
    enum ConnectionStatus: Equatable {
        case idle
        case testing
        case success(String)
        case failure(String)
    }

    @Published var config: AppConfig
    @Published var accessibilityTrusted: Bool = false
    @Published var launchAtLogin: Bool = false
    @Published var recordingSlot: HotkeySlot?
    @Published var hotkeyError: String?
    @Published var generalError: String?
    @Published var connectionStatus: ConnectionStatus = .idle
    @Published var isAPISectionExpanded: Bool = false
    @Published var customPersonaEditorHeight: CGFloat = 96

    private let configStore: ConfigStore
    private let hotkeyManager: HotkeyManager
    private let launchAtLoginManager: LaunchAtLoginManager
    private let translationClient: TranslationClient
    private let onQuit: @MainActor () -> Void
    private var keyMonitor: Any?
    private var dragStartEditorHeight: CGFloat?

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
        let loaded = configStore.load()
        self.config = loaded
        self.isAPISectionExpanded = loaded.api.resolvedAPIKey().isEmpty
        refreshSystemState()
    }

    var hasEffectiveAPIKey: Bool {
        !config.api.resolvedAPIKey().isEmpty
    }

    var usingEnvAPIKey: Bool {
        config.api.apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && hasEffectiveAPIKey
    }

    func refreshSystemState() {
        accessibilityTrusted = SystemTextInteractor.isAccessibilityTrusted()
        launchAtLogin = launchAtLoginManager.isEnabled
    }

    func selectPreset(_ preset: PersonaPreset) {
        config.persona.selection = .preset(preset)
        persistConfig()
    }

    func selectCustomPersona() {
        config.persona.selection = .custom
        persistConfig()
    }

    func updateActivePromptText(_ text: String) {
        config.persona.activeEditorText = text
        persistConfig()
    }

    func resetActivePrompt() {
        config.persona.resetActivePrompt()
        persistConfig()
    }

    func updateCustomPersonaEditorHeight(dragTranslationY: CGFloat) {
        let base = dragStartEditorHeight ?? customPersonaEditorHeight
        if dragStartEditorHeight == nil {
            dragStartEditorHeight = base
        }
        customPersonaEditorHeight = min(max(base + dragTranslationY, 76), 320)
    }

    func endCustomPersonaEditorResize() {
        dragStartEditorHeight = nil
    }

    func updateAPIKey(_ value: String) {
        config.api.apiKey = value
        connectionStatus = .idle
        persistConfig()
    }

    func updateBaseURL(_ value: String) {
        config.api.baseURL = value
        connectionStatus = .idle
        persistConfig()
    }

    func updateModel(_ value: String) {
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
        removeKeyMonitor()
        let other = (slot == .colloquial) ? config.hotkeys.persona : config.hotkeys.colloquial
        if let validationError = binding.validate(against: other) {
            hotkeyError = validationError.message
            recordingSlot = nil
            hotkeyManager.resume()
            return
        }

        var updated = config.hotkeys
        switch slot {
        case .colloquial:
            updated.colloquial = binding
        case .persona:
            updated.persona = binding
        }

        recordingSlot = nil
        hotkeyManager.resume()

        do {
            try hotkeyManager.apply(updated)
            config.hotkeys = updated
            hotkeyError = nil
            persistConfig()
        } catch let error as Smart1Error {
            hotkeyError = error.hudMessage
        } catch {
            hotkeyError = "快捷键注册失败"
        }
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

    func resetHotkeysToDefault() {
        endRecording()
        let defaults = HotkeyConfig.default
        do {
            try hotkeyManager.apply(defaults)
            config.hotkeys = defaults
            hotkeyError = nil
            persistConfig()
        } catch let error as Smart1Error {
            hotkeyError = error.hudMessage
        } catch {
            hotkeyError = "恢复默认快捷键失败"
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
        connectionStatus = .testing
        let snapshotAPI = config.api
        let client = translationClient
        Task {
            let start = Date()
            do {
                let output = try await client.translate("你好，连接测试", mode: .colloquial(), config: snapshotAPI)
                let elapsed = Date().timeIntervalSince(start)
                let elapsedStr = String(format: "%.1fs", elapsed)
                connectionStatus = .success("可用 (\(elapsedStr))：\(output)")
            } catch let error as Smart1Error {
                connectionStatus = .failure(error.hudMessage)
            } catch {
                connectionStatus = .failure(error.localizedDescription)
            }
        }
    }

    func requestAccessibilityPermission() {
        SystemTextInteractor.promptAccessibilityPermission()
        SystemTextInteractor.openAccessibilitySettings()
    }

    func quit() {
        onQuit()
    }

    private func persistConfig() {
        do {
            try configStore.save(config)
            generalError = nil
        } catch {
            generalError = "保存配置失败：\(error.localizedDescription)"
        }
    }
}

struct PopoverView: View {
    @ObservedObject var viewModel: Smart1ViewModel

    init(viewModel: Smart1ViewModel) {
        self.viewModel = viewModel
    }

    private let presetColumns = [
        GridItem(.flexible(), spacing: 6),
        GridItem(.flexible(), spacing: 6),
        GridItem(.flexible(), spacing: 6)
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            headerSection
            Divider()
            hotkeysSection
            Divider()
            personaSection
            Divider()
            apiSection
            Divider()
            footerSection
        }
        .padding(14)
        .frame(width: 340, alignment: .topLeading)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear {
            viewModel.refreshSystemState()
        }
    }

    private var headerSection: some View {
        HStack(spacing: 8) {
            Image(systemName: "character.bubble.fill")
                .font(.system(size: 16))
                .foregroundStyle(Color.accentColor)

            VStack(alignment: .leading, spacing: 1) {
                Text("smart1")
                    .font(.system(size: 14, weight: .semibold))
                Text("任意输入框一键原地英译")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }

            Spacer()

            if viewModel.accessibilityTrusted {
                Label("已授权", systemImage: "checkmark.shield.fill")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.green)
            } else {
                Button {
                    viewModel.requestAccessibilityPermission()
                } label: {
                    Label("授予辅助功能", systemImage: "exclamationmark.shield.fill")
                        .font(.system(size: 11, weight: .medium))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .tint(.orange)
            }
        }
    }

    private var hotkeysSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("全局快捷键")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                if viewModel.config.hotkeys != .default {
                    Button("恢复默认") {
                        viewModel.resetHotkeysToDefault()
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 11))
                    .foregroundStyle(Color.accentColor)
                }
            }

            HStack {
                Text("口语模式（走「口语化」）")
                    .font(.system(size: 12.5))
                Spacer()
                ShortcutRecorderButton(
                    binding: viewModel.config.hotkeys.colloquial,
                    isRecording: viewModel.recordingSlot == .colloquial,
                    onToggleRecording: { viewModel.toggleRecording(.colloquial) }
                )
            }

            HStack {
                Text("Persona 模式（走当前选中）")
                    .font(.system(size: 12.5))
                Spacer()
                ShortcutRecorderButton(
                    binding: viewModel.config.hotkeys.persona,
                    isRecording: viewModel.recordingSlot == .persona,
                    onToggleRecording: { viewModel.toggleRecording(.persona) }
                )
            }

            if let error = viewModel.hotkeyError {
                Text(error)
                    .font(.system(size: 11))
                    .foregroundStyle(.orange)
            }
        }
    }

    private var personaSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Persona 与提示词（\(viewModel.config.hotkeys.persona.displayString) 生效）")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text(activeSelectionLabel)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Color.accentColor)
            }

            LazyVGrid(columns: presetColumns, spacing: 6) {
                ForEach(PersonaPreset.allCases) { preset in
                    let selected = viewModel.config.persona.selection == .preset(preset)
                    personaChip(title: preset.displayName, isSelected: selected) {
                        viewModel.selectPreset(preset)
                    }
                }
                personaChip(
                    title: "自定义",
                    isSelected: viewModel.config.persona.selection == .custom
                ) {
                    viewModel.selectCustomPersona()
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("提示词（可直接改，自动保存）")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    Spacer()
                    if viewModel.config.persona.canResetActivePrompt {
                        Button(viewModel.config.persona.selection == .custom ? "清空" : "恢复默认") {
                            viewModel.resetActivePrompt()
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 11))
                        .foregroundStyle(Color.accentColor)
                    }
                }

                VStack(spacing: 0) {
                    ZStack(alignment: .topLeading) {
                        TextEditor(
                            text: Binding(
                                get: { viewModel.config.persona.activeEditorText },
                                set: { viewModel.updateActivePromptText($0) }
                            )
                        )
                        .font(.system(size: 12))
                        .scrollContentBackground(.hidden)
                        .padding(6)
                        .frame(height: viewModel.customPersonaEditorHeight)

                        if viewModel.config.persona.activeEditorText.isEmpty {
                            Text("输入角色/语气/要求，支持多行详细描述…\n例如：像硅谷资深后端工程师写英文 PR 评论，简洁直接")
                                .font(.system(size: 12))
                                .foregroundStyle(.tertiary)
                                .padding(.horizontal, 11)
                                .padding(.vertical, 8)
                                .allowsHitTesting(false)
                        }
                    }

                    // Bottom resize handle
                    HStack {
                        Spacer()
                        Capsule()
                            .fill(Color(nsColor: .tertiaryLabelColor))
                            .frame(width: 28, height: 3)
                        Spacer()
                    }
                    .frame(height: 12)
                    .contentShape(Rectangle())
                    .onHover { hovering in
                        if hovering {
                            NSCursor.resizeUpDown.push()
                        } else {
                            NSCursor.pop()
                        }
                    }
                    .gesture(
                        DragGesture(minimumDistance: 1)
                            .onChanged { value in
                                viewModel.updateCustomPersonaEditorHeight(dragTranslationY: value.translation.height)
                            }
                            .onEnded { _ in
                                viewModel.endCustomPersonaEditorResize()
                            }
                    )
                }
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(Color(nsColor: .textBackgroundColor))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .stroke(Color(nsColor: .separatorColor), lineWidth: 1)
                )
            }
        }
    }

    private var activeSelectionLabel: String {
        switch viewModel.config.persona.selection {
        case .preset(let preset):
            return preset.displayName
        case .custom:
            return "自定义"
        }
    }

    private func personaChip(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: isSelected ? .semibold : .regular))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 5)
                .foregroundStyle(isSelected ? Color.white : Color.primary)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(isSelected ? Color.accentColor : Color(nsColor: .controlBackgroundColor))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .stroke(isSelected ? Color.clear : Color(nsColor: .separatorColor).opacity(0.6), lineWidth: 0.7)
                )
        }
        .buttonStyle(.plain)
    }

    private var apiSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                viewModel.isAPISectionExpanded.toggle()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: viewModel.isAPISectionExpanded ? "chevron.down" : "chevron.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 12, height: 12)

                    Text("API 配置")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.secondary)

                    Spacer()

                    if viewModel.hasEffectiveAPIKey {
                        Text(viewModel.config.api.model)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(.secondary)
                    } else {
                        Text("未配置 Key")
                            .font(.system(size: 11))
                            .foregroundStyle(.orange)
                    }
                }
                .padding(.vertical, 3)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if viewModel.isAPISectionExpanded {
                VStack(alignment: .leading, spacing: 8) {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            Text("API Key")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                            Spacer()
                            if viewModel.usingEnvAPIKey {
                                Text("已读取 DEEPSEEK_API_KEY")
                                    .font(.system(size: 10))
                                    .foregroundStyle(.green)
                            }
                        }
                        SecureField(
                            "sk-...",
                            text: Binding(
                                get: { viewModel.config.api.apiKey },
                                set: { viewModel.updateAPIKey($0) }
                            )
                        )
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 12))
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        Text("Base URL")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                        TextField(
                            APIConfig.defaultBaseURL,
                            text: Binding(
                                get: { viewModel.config.api.baseURL },
                                set: { viewModel.updateBaseURL($0) }
                            )
                        )
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 12))
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        Text("Model")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                        TextField(
                            APIConfig.defaultModel,
                            text: Binding(
                                get: { viewModel.config.api.model },
                                set: { viewModel.updateModel($0) }
                            )
                        )
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 12))
                    }

                    HStack(spacing: 8) {
                        Button {
                            viewModel.testConnection()
                        } label: {
                            if viewModel.connectionStatus == .testing {
                                Text("测试中…")
                            } else {
                                Text("测试连接")
                            }
                        }
                        .controlSize(.small)
                        .disabled(viewModel.connectionStatus == .testing)

                        Text("~/.smart1/config.json")
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(.tertiary)
                        Spacer()
                    }

                    switch viewModel.connectionStatus {
                    case .idle, .testing:
                        EmptyView()
                    case .success(let msg):
                        Text(msg)
                            .font(.system(size: 11))
                            .foregroundStyle(.green)
                            .lineLimit(2)
                    case .failure(let msg):
                        Text(msg)
                            .font(.system(size: 11))
                            .foregroundStyle(.orange)
                            .lineLimit(2)
                    }
                }
                .padding(.top, 8)
            }
        }
    }

    private var footerSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let generalError = viewModel.generalError {
                Text(generalError)
                    .font(.system(size: 11))
                    .foregroundStyle(.orange)
            }

            HStack {
                Toggle(
                    "开机自启",
                    isOn: Binding(
                        get: { viewModel.launchAtLogin },
                        set: { viewModel.toggleLaunchAtLogin($0) }
                    )
                )
                .toggleStyle(.checkbox)
                .font(.system(size: 12))

                Spacer()

                Button("退出 smart1") {
                    viewModel.quit()
                }
                .controlSize(.small)
            }
        }
    }
}

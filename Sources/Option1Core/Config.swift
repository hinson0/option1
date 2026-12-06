import Foundation

public struct APIConfig: Codable, Equatable, Sendable {
    public static let defaultBaseURL = "https://api.deepseek.com/v1"
    public static let defaultModel = "deepseek-chat"

    public var apiKey: String
    public var baseURL: String
    public var model: String

    public init(
        apiKey: String = "",
        baseURL: String = APIConfig.defaultBaseURL,
        model: String = APIConfig.defaultModel
    ) {
        self.apiKey = apiKey
        self.baseURL = baseURL
        self.model = model
    }

    public static let `default` = APIConfig()

    public var isOfficialDeepSeekEndpoint: Bool {
        guard let url = URL(string: baseURL.trimmingCharacters(in: .whitespacesAndNewlines)),
              url.scheme?.lowercased() == "https",
              let host = url.host?.lowercased() else {
            return false
        }
        return host == "api.deepseek.com" || host == "deepseek.com" || host.hasSuffix(".deepseek.com")
    }

    public func resolvedAPIKey(
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> String {
        let stored = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if !stored.isEmpty {
            return stored
        }
        guard isOfficialDeepSeekEndpoint else {
            return ""
        }
        return (environment["DEEPSEEK_API_KEY"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

public enum ActivePersonaSelection: Codable, Equatable, Hashable, Sendable {
    case preset(PersonaPreset)
    case custom

    private enum CodingKeys: String, CodingKey {
        case preset
        case custom
    }

    private enum PresetAssociatedKeys: String, CodingKey {
        case _0
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if container.contains(.custom) {
            _ = try container.nestedContainer(keyedBy: PresetAssociatedKeys.self, forKey: .custom)
            self = .custom
            return
        }
        guard container.contains(.preset) else {
            self = .preset(.formal)
            return
        }
        let nested = try container.nestedContainer(keyedBy: PresetAssociatedKeys.self, forKey: .preset)
        let raw = try nested.decode(String.self, forKey: ._0)
        self = .preset(PersonaPreset(rawValue: raw) ?? .formal)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .preset(let preset):
            var nested = container.nestedContainer(keyedBy: PresetAssociatedKeys.self, forKey: .preset)
            try nested.encode(preset.rawValue, forKey: ._0)
        case .custom:
            _ = container.nestedContainer(keyedBy: PresetAssociatedKeys.self, forKey: .custom)
        }
    }
}

public struct PersonaConfig: Codable, Equatable, Sendable {
    public var inPlaceSelection: ActivePersonaSelection
    public var popupSelection: ActivePersonaSelection
    public var customText: String
    public var presetPrompts: [String: String]

    public init(
        inPlaceSelection: ActivePersonaSelection = .preset(.colloquial),
        popupSelection: ActivePersonaSelection = .preset(.formal),
        customText: String = "",
        presetPrompts: [String: String] = [:]
    ) {
        self.inPlaceSelection = inPlaceSelection
        self.popupSelection = popupSelection
        self.customText = customText
        self.presetPrompts = presetPrompts
    }

    private enum CodingKeys: String, CodingKey {
        case inPlaceSelection
        case popupSelection
        case customText
        case presetPrompts
    }

    private enum LegacyCodingKeys: String, CodingKey {
        case selection
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.inPlaceSelection = (try? container.decode(ActivePersonaSelection.self, forKey: .inPlaceSelection)) ?? .preset(.colloquial)
        if container.contains(.inPlaceSelection) || container.contains(.popupSelection) {
            self.popupSelection = (try? container.decode(ActivePersonaSelection.self, forKey: .popupSelection)) ?? .preset(.formal)
        } else {
            let legacy = try decoder.container(keyedBy: LegacyCodingKeys.self)
            self.popupSelection = (try? legacy.decode(ActivePersonaSelection.self, forKey: .selection)) ?? .preset(.formal)
        }
        self.customText = (try? container.decode(String.self, forKey: .customText)) ?? ""
        self.presetPrompts = (try? container.decode([String: String].self, forKey: .presetPrompts)) ?? [:]
    }

    public static let `default` = PersonaConfig()

    public func prompt(for preset: PersonaPreset) -> String {
        presetPrompts[preset.rawValue] ?? preset.instruction
    }

    public mutating func setPrompt(_ text: String, for preset: PersonaPreset) {
        if text == preset.instruction {
            presetPrompts.removeValue(forKey: preset.rawValue)
        } else {
            presetPrompts[preset.rawValue] = text
        }
    }

    public mutating func resetPrompt(for preset: PersonaPreset) {
        presetPrompts.removeValue(forKey: preset.rawValue)
    }

    public func isPromptCustomized(for preset: PersonaPreset) -> Bool {
        guard let override = presetPrompts[preset.rawValue] else { return false }
        return override != preset.instruction
    }

    public func editorText(for selection: ActivePersonaSelection) -> String {
        switch selection {
        case .preset(let preset): return prompt(for: preset)
        case .custom: return customText
        }
    }

    public mutating func setEditorText(_ text: String, for selection: ActivePersonaSelection) {
        switch selection {
        case .preset(let preset): setPrompt(text, for: preset)
        case .custom: customText = text
        }
    }

    public func canResetPrompt(for selection: ActivePersonaSelection) -> Bool {
        switch selection {
        case .preset(let preset):
            return isPromptCustomized(for: preset)
        case .custom:
            return !customText.isEmpty
        }
    }

    public mutating func resetPrompt(for selection: ActivePersonaSelection) {
        switch selection {
        case .preset(let preset):
            resetPrompt(for: preset)
        case .custom:
            customText = ""
        }
    }

    public var resolvedColloquialMode: TranslationMode {
        .colloquial(prompt(for: .colloquial))
    }

    public var resolvedInPlaceMode: TranslationMode {
        resolvedMode(for: inPlaceSelection)
    }

    public var resolvedPopupMode: TranslationMode {
        resolvedMode(for: popupSelection)
    }

    public func resolvedMode(for selection: ActivePersonaSelection) -> TranslationMode {
        switch selection {
        case .preset(.colloquial):
            return resolvedColloquialMode
        case .preset(let preset):
            return .persona(label: preset.displayName, instruction: prompt(for: preset))
        case .custom:
            let trimmed = customText.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                return resolvedColloquialMode
            }
            return .persona(label: "自定义", instruction: trimmed)
        }
    }
}

public enum TranslationDirection: String, CaseIterable, Codable, Identifiable, Equatable, Sendable {
    case auto
    case toTarget

    public static let toEnglish: TranslationDirection = .toTarget

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .auto: "双向自动互译"
        case .toTarget: "固定译为目标语言"
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        switch raw {
        case "auto":
            self = .auto
        case "toTarget", "toEnglish":
            self = .toTarget
        default:
            self = .auto
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

public struct TranslationBehaviorConfig: Codable, Equatable, Sendable {
    public var nativeLanguage: TranslationLanguage
    public var targetLanguage: TargetLanguageChoice
    public var customTargetLanguage: String
    public var direction: TranslationDirection
    public var showCardOnReadOnly: Bool

    public init(
        nativeLanguage: TranslationLanguage = .simplifiedChinese,
        targetLanguage: TargetLanguageChoice = .preset(.english),
        customTargetLanguage: String = "",
        direction: TranslationDirection = .auto,
        showCardOnReadOnly: Bool = true
    ) {
        self.nativeLanguage = nativeLanguage
        self.targetLanguage = targetLanguage
        self.customTargetLanguage = customTargetLanguage
        self.direction = direction
        self.showCardOnReadOnly = showCardOnReadOnly
    }

    public static let `default` = TranslationBehaviorConfig()

    private enum CodingKeys: String, CodingKey {
        case nativeLanguage
        case targetLanguage
        case customTargetLanguage
        case direction
        case showCardOnReadOnly
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.nativeLanguage = (try? container.decode(TranslationLanguage.self, forKey: .nativeLanguage)) ?? .simplifiedChinese
        self.targetLanguage = (try? container.decode(TargetLanguageChoice.self, forKey: .targetLanguage)) ?? .preset(.english)
        if targetLanguage == .preset(nativeLanguage) {
            targetLanguage = .preset(TranslationLanguage.fallbackTarget(avoiding: nativeLanguage))
        }
        let customName = (try? container.decode(String.self, forKey: .customTargetLanguage)) ?? ""
        self.customTargetLanguage = ResolvedTargetLanguage.sanitizeCustomName(customName)
        self.direction = (try? container.decode(TranslationDirection.self, forKey: .direction)) ?? .auto
        self.showCardOnReadOnly = (try? container.decode(Bool.self, forKey: .showCardOnReadOnly)) ?? true
    }

    public var resolvedTargetLanguage: ResolvedTargetLanguage {
        ResolvedTargetLanguage.resolve(
            choice: targetLanguage,
            customName: customTargetLanguage,
            nativeLanguage: nativeLanguage
        )
    }

    public func resolvedTargetLanguage(for overrideChoice: TargetLanguageChoice) -> ResolvedTargetLanguage {
        ResolvedTargetLanguage.resolve(
            choice: overrideChoice,
            customName: customTargetLanguage,
            nativeLanguage: nativeLanguage
        )
    }

    public var availableTargetLanguages: [TranslationLanguage] {
        TranslationLanguage.allCases.filter { $0 != nativeLanguage }
    }

    public var quickTargetLanguages: [TranslationLanguage] {
        availableTargetLanguages.filter { $0.isQuickDefault }
    }

    public var moreTargetLanguages: [TranslationLanguage] {
        availableTargetLanguages.filter { !$0.isQuickDefault }
    }

    public var hasNonEmptyCustomTargetLanguage: Bool {
        !customTargetLanguage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public mutating func updateNativeLanguage(_ newNative: TranslationLanguage) {
        let previousNative = nativeLanguage
        nativeLanguage = newNative
        if case .preset(let currentTarget) = targetLanguage, currentTarget == newNative {
            targetLanguage = .preset(previousNative == newNative ? TranslationLanguage.fallbackTarget(avoiding: newNative) : previousNative)
        }
    }
}

public enum AppAppearance: String, CaseIterable, Codable, Identifiable, Equatable, Sendable {
    case dark
    case light
    case system

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .dark: "深色"
        case .light: "浅色"
        case .system: "跟随系统"
        }
    }
}

public enum MenuBarClickAction: String, CaseIterable, Codable, Identifiable, Equatable, Sendable {
    case openMainWindow
    case showQuickMenu

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .openMainWindow: "打开主窗口"
        case .showQuickMenu: "轻量快捷菜单"
        }
    }
}

public enum HUDPosition: String, CaseIterable, Codable, Identifiable, Equatable, Sendable {
    case bottomCenter
    case nearCursor

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .bottomCenter: "屏幕底部居中"
        case .nearCursor: "跟随当前光标"
        }
    }
}

public struct UIConfig: Codable, Equatable, Sendable {
    public var appearance: AppAppearance
    public var menuBarClickAction: MenuBarClickAction
    public var hudPosition: HUDPosition
    public var showMenuBarLanguageBadge: Bool

    public init(
        appearance: AppAppearance = .dark,
        menuBarClickAction: MenuBarClickAction = .openMainWindow,
        hudPosition: HUDPosition = .bottomCenter,
        showMenuBarLanguageBadge: Bool = true
    ) {
        self.appearance = appearance
        self.menuBarClickAction = menuBarClickAction
        self.hudPosition = hudPosition
        self.showMenuBarLanguageBadge = showMenuBarLanguageBadge
    }

    public static let `default` = UIConfig()

    private enum CodingKeys: String, CodingKey {
        case appearance
        case menuBarClickAction
        case hudPosition
        case showMenuBarLanguageBadge
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.appearance = (try? container.decode(AppAppearance.self, forKey: .appearance)) ?? .dark
        self.menuBarClickAction = (try? container.decode(MenuBarClickAction.self, forKey: .menuBarClickAction)) ?? .openMainWindow
        self.hudPosition = (try? container.decode(HUDPosition.self, forKey: .hudPosition)) ?? .bottomCenter
        self.showMenuBarLanguageBadge = (try? container.decode(Bool.self, forKey: .showMenuBarLanguageBadge)) ?? true
    }
}

public struct UpdateConfig: Codable, Equatable, Sendable {
    public var autoCheckEnabled: Bool
    public var lastCheckDate: Date?
    public var lastAttemptDate: Date?

    public init(
        autoCheckEnabled: Bool = true,
        lastCheckDate: Date? = nil,
        lastAttemptDate: Date? = nil
    ) {
        self.autoCheckEnabled = autoCheckEnabled
        self.lastCheckDate = lastCheckDate
        self.lastAttemptDate = lastAttemptDate
    }

    public static let `default` = UpdateConfig()

    private enum CodingKeys: String, CodingKey {
        case autoCheckEnabled
        case lastCheckDate
        case lastAttemptDate
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.autoCheckEnabled = (try? container.decode(Bool.self, forKey: .autoCheckEnabled)) ?? true
        self.lastCheckDate = try? container.decodeIfPresent(Date.self, forKey: .lastCheckDate)
        self.lastAttemptDate = try? container.decodeIfPresent(Date.self, forKey: .lastAttemptDate)
    }
}

public struct AppConfig: Codable, Equatable, Sendable {
    public var api: APIConfig
    public var persona: PersonaConfig
    public var hotkeys: HotkeyConfig
    public var translation: TranslationBehaviorConfig
    public var ui: UIConfig
    public var update: UpdateConfig

    public init(
        api: APIConfig = .default,
        persona: PersonaConfig = .default,
        hotkeys: HotkeyConfig = .default,
        translation: TranslationBehaviorConfig = .default,
        ui: UIConfig = .default,
        update: UpdateConfig = .default
    ) {
        self.api = api
        self.persona = persona
        self.hotkeys = hotkeys
        self.translation = translation
        self.ui = ui
        self.update = update
    }

    public static let `default` = AppConfig()

    private enum CodingKeys: String, CodingKey {
        case api
        case persona
        case hotkeys
        case translation
        case ui
        case update
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.api = (try? container.decode(APIConfig.self, forKey: .api)) ?? .default
        self.persona = (try? container.decode(PersonaConfig.self, forKey: .persona)) ?? .default
        self.hotkeys = (try? container.decode(HotkeyConfig.self, forKey: .hotkeys)) ?? .default
        self.translation = (try? container.decode(TranslationBehaviorConfig.self, forKey: .translation)) ?? .default
        self.ui = (try? container.decode(UIConfig.self, forKey: .ui)) ?? .default
        self.update = (try? container.decode(UpdateConfig.self, forKey: .update)) ?? .default
    }
}

public final class ConfigStore: Sendable {
    public let fileURL: URL
    public let legacyFileURL: URL?

    public static var defaultFileURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".option1", isDirectory: true)
            .appendingPathComponent("config.json", isDirectory: false)
    }

    public static var legacySmart1FileURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".smart1", isDirectory: true)
            .appendingPathComponent("config.json", isDirectory: false)
    }

    public init(
        fileURL: URL = ConfigStore.defaultFileURL,
        legacyFileURL: URL? = nil
    ) {
        self.fileURL = fileURL
        if let legacyFileURL {
            self.legacyFileURL = legacyFileURL
        } else if fileURL == ConfigStore.defaultFileURL {
            self.legacyFileURL = ConfigStore.legacySmart1FileURL
        } else {
            self.legacyFileURL = nil
        }
    }

    public func load() -> AppConfig {
        let fm = FileManager.default
        let decoder = JSONDecoder()

        if fm.fileExists(atPath: fileURL.path) {
            guard let data = try? Data(contentsOf: fileURL),
                  let decoded = try? decoder.decode(AppConfig.self, from: data) else {
                return .default
            }
            return decoded
        }

        if let legacyFileURL,
           let legacyData = try? Data(contentsOf: legacyFileURL),
           let migrated = try? decoder.decode(AppConfig.self, from: legacyData) {
            try? save(migrated)
            return migrated
        }

        return .default
    }

    public func save(_ config: AppConfig) throws {
        let fm = FileManager.default
        let dirURL = fileURL.deletingLastPathComponent()
        if !fm.fileExists(atPath: dirURL.path) {
            try fm.createDirectory(
                at: dirURL,
                withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700]
            )
        }
        try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: dirURL.path)

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(config)
        try data.write(to: fileURL, options: [.atomic])
        try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: fileURL.path)
    }
}

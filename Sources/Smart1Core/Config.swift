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

    public func resolvedAPIKey(
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> String {
        let stored = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if !stored.isEmpty {
            return stored
        }
        return (environment["DEEPSEEK_API_KEY"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

public enum ActivePersonaSelection: Codable, Equatable, Sendable {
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
            self = .custom
            return
        }
        if let nested = try? container.nestedContainer(keyedBy: PresetAssociatedKeys.self, forKey: .preset),
           let raw = try? nested.decode(String.self, forKey: ._0) {
            if let preset = PersonaPreset(rawValue: raw) {
                self = .preset(preset)
            } else {
                // Resilient migration for removed legacy presets (e.g. technical/legal/advertising)
                self = .preset(.computerScience)
            }
            return
        }
        self = .preset(.computerScience)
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
    public var selection: ActivePersonaSelection
    public var customText: String
    public var presetPrompts: [String: String]

    public init(
        selection: ActivePersonaSelection = .preset(.computerScience),
        customText: String = "",
        presetPrompts: [String: String] = [:]
    ) {
        self.selection = selection
        self.customText = customText
        self.presetPrompts = presetPrompts
    }

    private enum CodingKeys: String, CodingKey {
        case selection
        case customText
        case presetPrompts
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.selection = (try? container.decode(ActivePersonaSelection.self, forKey: .selection)) ?? .preset(.computerScience)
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

    public var activeEditorText: String {
        get {
            switch selection {
            case .preset(let preset):
                return prompt(for: preset)
            case .custom:
                return customText
            }
        }
        set {
            switch selection {
            case .preset(let preset):
                setPrompt(newValue, for: preset)
            case .custom:
                customText = newValue
            }
        }
    }

    public var canResetActivePrompt: Bool {
        switch selection {
        case .preset(let preset):
            return isPromptCustomized(for: preset)
        case .custom:
            return !customText.isEmpty
        }
    }

    public mutating func resetActivePrompt() {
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

    public var resolvedMode: TranslationMode {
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

public struct AppConfig: Codable, Equatable, Sendable {
    public var api: APIConfig
    public var persona: PersonaConfig
    public var hotkeys: HotkeyConfig

    public init(
        api: APIConfig = .default,
        persona: PersonaConfig = .default,
        hotkeys: HotkeyConfig = .default
    ) {
        self.api = api
        self.persona = persona
        self.hotkeys = hotkeys
    }

    public static let `default` = AppConfig()

    private enum CodingKeys: String, CodingKey {
        case api
        case persona
        case hotkeys
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.api = (try? container.decode(APIConfig.self, forKey: .api)) ?? .default
        self.persona = (try? container.decode(PersonaConfig.self, forKey: .persona)) ?? .default
        self.hotkeys = (try? container.decode(HotkeyConfig.self, forKey: .hotkeys)) ?? .default
    }
}

public final class ConfigStore: Sendable {
    public let fileURL: URL

    public static var defaultFileURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".smart1", isDirectory: true)
            .appendingPathComponent("config.json", isDirectory: false)
    }

    public init(fileURL: URL = ConfigStore.defaultFileURL) {
        self.fileURL = fileURL
    }

    public func load() -> AppConfig {
        guard let data = try? Data(contentsOf: fileURL) else {
            return .default
        }
        let decoder = JSONDecoder()
        return (try? decoder.decode(AppConfig.self, from: data)) ?? .default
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

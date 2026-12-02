import Foundation
import Testing
@testable import Smart1Core

@Suite("ConfigTests")
struct ConfigTests {
    @Test("Default config targets DeepSeek OpenAI-compatible API and Option+1/2 hotkeys")
    func defaultsAreCorrect() {
        let config = AppConfig.default
        #expect(config.api.baseURL == "https://api.deepseek.com/v1")
        #expect(config.api.model == "deepseek-chat")
        #expect(config.api.apiKey == "")
        #expect(config.hotkeys == .default)
        #expect(config.persona.selection == .preset(.computerScience))
    }

    @Test("Resolved API key prefers stored key and falls back to DEEPSEEK_API_KEY env")
    func apiKeyFallback() {
        let emptyStored = APIConfig(apiKey: "   ", baseURL: APIConfig.defaultBaseURL, model: APIConfig.defaultModel)
        #expect(emptyStored.resolvedAPIKey(environment: ["DEEPSEEK_API_KEY": " sk-env-123 "]) == "sk-env-123")

        let explicitStored = APIConfig(apiKey: " sk-file-456 ", baseURL: APIConfig.defaultBaseURL, model: APIConfig.defaultModel)
        #expect(explicitStored.resolvedAPIKey(environment: ["DEEPSEEK_API_KEY": "sk-env-123"]) == "sk-file-456")
    }

    @Test("ConfigStore returns defaults when file does not exist")
    func loadMissingReturnsDefaults() {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("smart1-cfg-\(UUID().uuidString)")
        let fileURL = tempDir.appendingPathComponent("config.json")
        let store = ConfigStore(fileURL: fileURL)

        #expect(store.load() == .default)
    }

    @Test("ConfigStore persists config JSON with 0700 directory and 0600 file permissions")
    func saveAndLoadWithSecurePermissions() throws {
        let tempRoot = FileManager.default.temporaryDirectory.appendingPathComponent("smart1-cfg-\(UUID().uuidString)")
        let configDir = tempRoot.appendingPathComponent(".smart1")
        let fileURL = configDir.appendingPathComponent("config.json")
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let store = ConfigStore(fileURL: fileURL)
        let saved = AppConfig(
            api: APIConfig(apiKey: "sk-test-secret", baseURL: "https://api.deepseek.com/v1", model: "deepseek-chat"),
            persona: PersonaConfig(selection: .custom, customText: "Senior backend engineer reviewing a PR"),
            hotkeys: HotkeyConfig(
                colloquial: HotkeyBinding(keyCode: 12, modifiers: [.option]),
                persona: HotkeyBinding(keyCode: 13, modifiers: [.option])
            )
        )

        try store.save(saved)
        let loaded = store.load()
        #expect(loaded == saved)

        let dirAttrs = try FileManager.default.attributesOfItem(atPath: configDir.path)
        let fileAttrs = try FileManager.default.attributesOfItem(atPath: fileURL.path)
        let dirMode = (dirAttrs[.posixPermissions] as? NSNumber)?.uint16Value ?? 0
        let fileMode = (fileAttrs[.posixPermissions] as? NSNumber)?.uint16Value ?? 0

        #expect((dirMode & 0o777) == 0o700)
        #expect((fileMode & 0o777) == 0o600)
    }

    @Test("Default ConfigStore path points to ~/.smart1/config.json")
    func defaultFilePath() {
        let expected = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".smart1")
            .appendingPathComponent("config.json")
        #expect(ConfigStore.defaultFileURL == expected)
    }

    @Test("Preset prompt overrides persist, feed Slot 1/2 modes, and reset cleanly to defaults")
    func presetPromptOverridesAndReset() {
        var persona = PersonaConfig.default
        #expect(persona.prompt(for: .colloquial) == PersonaPreset.colloquial.instruction)

        persona.setPrompt("Keep it casual without slang like whatcha.", for: .colloquial)
        #expect(persona.isPromptCustomized(for: .colloquial) == true)
        #expect(persona.resolvedColloquialMode == .colloquial("Keep it casual without slang like whatcha."))

        persona.resetPrompt(for: .colloquial)
        #expect(persona.isPromptCustomized(for: .colloquial) == false)
        #expect(persona.prompt(for: .colloquial) == PersonaPreset.colloquial.instruction)
    }

    @Test("Legacy config JSON with removed preset preserves API key and migrates cleanly")
    func legacyConfigMigrationPreservesAPIKey() throws {
        let tempRoot = FileManager.default.temporaryDirectory.appendingPathComponent("smart1-legacy-\(UUID().uuidString)")
        let fileURL = tempRoot.appendingPathComponent("config.json")
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let legacyJSON = """
        {
          "api": {
            "apiKey": "sk-keep-me",
            "baseURL": "https://api.deepseek.com/v1",
            "model": "deepseek-chat"
          },
          "hotkeys": {
            "colloquial": { "keyCode": 18, "modifiers": 2 },
            "persona": { "keyCode": 19, "modifiers": 2 }
          },
          "persona": {
            "customText": "my custom prompt",
            "selection": { "preset": { "_0": "technical" } }
          }
        }
        """
        try Data(legacyJSON.utf8).write(to: fileURL)

        let loaded = ConfigStore(fileURL: fileURL).load()
        #expect(loaded.api.apiKey == "sk-keep-me")
        #expect(loaded.persona.customText == "my custom prompt")
        #expect(loaded.persona.selection == .preset(.computerScience))
    }
}

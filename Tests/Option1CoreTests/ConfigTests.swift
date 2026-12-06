import Foundation
import Testing
@testable import Option1Core

@Suite("ConfigTests")
struct ConfigTests {
    @Test("Default config targets DeepSeek OpenAI-compatible API and Option+1/2 hotkeys")
    func defaultsAreCorrect() {
        let config = AppConfig.default
        #expect(config.api.baseURL == "https://api.deepseek.com/v1")
        #expect(config.api.model == "deepseek-chat")
        #expect(config.api.apiKey == "")
        #expect(config.hotkeys == .default)
        #expect(config.persona.inPlaceSelection == .preset(.colloquial))
        #expect(config.persona.popupSelection == .preset(.formal))
        #expect(config.translation.nativeLanguage == .simplifiedChinese)
        #expect(config.translation.targetLanguage == .preset(.english))
        #expect(config.translation.customTargetLanguage == "")
        #expect(config.translation.direction == .auto)
        #expect(config.translation.showCardOnReadOnly == true)
        #expect(config.ui.appearance == .dark)
        #expect(config.ui.menuBarClickAction == .openMainWindow)
        #expect(config.ui.hudPosition == .bottomCenter)
        #expect(config.ui.showMenuBarLanguageBadge == true)
        #expect(config.update.autoCheckEnabled == true)
        #expect(config.update.lastCheckDate == nil)
        #expect(config.update.lastAttemptDate == nil)
    }

    @Test("Resolved API key prefers stored key and falls back to DEEPSEEK_API_KEY env")
    func apiKeyFallback() {
        let emptyStored = APIConfig(apiKey: "   ", baseURL: APIConfig.defaultBaseURL, model: APIConfig.defaultModel)
        #expect(emptyStored.resolvedAPIKey(environment: ["DEEPSEEK_API_KEY": " sk-env-123 "]) == "sk-env-123")

        let explicitStored = APIConfig(apiKey: " sk-file-456 ", baseURL: APIConfig.defaultBaseURL, model: APIConfig.defaultModel)
        #expect(explicitStored.resolvedAPIKey(environment: ["DEEPSEEK_API_KEY": "sk-env-123"]) == "sk-file-456")

        let thirdParty = APIConfig(apiKey: "", baseURL: "https://api.openai.com/v1", model: "gpt-4o-mini")
        #expect(thirdParty.resolvedAPIKey(environment: ["DEEPSEEK_API_KEY": "sk-env-123"]) == "")

        let spoofed = APIConfig(apiKey: "", baseURL: "https://deepseek.com.evil.example/v1", model: "x")
        #expect(spoofed.resolvedAPIKey(environment: ["DEEPSEEK_API_KEY": "sk-env-123"]) == "")
    }

    @Test("ConfigStore returns defaults when file does not exist")
    func loadMissingReturnsDefaults() {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("option1-cfg-\(UUID().uuidString)")
        let fileURL = tempDir.appendingPathComponent("config.json")
        let store = ConfigStore(fileURL: fileURL)

        #expect(store.load() == .default)
    }

    @Test("ConfigStore persists config JSON with 0700 directory and 0600 file permissions")
    func saveAndLoadWithSecurePermissions() throws {
        let tempRoot = FileManager.default.temporaryDirectory.appendingPathComponent("option1-cfg-\(UUID().uuidString)")
        let configDir = tempRoot.appendingPathComponent(".option1")
        let fileURL = configDir.appendingPathComponent("config.json")
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let store = ConfigStore(fileURL: fileURL)
        let saved = AppConfig(
            api: APIConfig(apiKey: "sk-test-secret", baseURL: "https://api.deepseek.com/v1", model: "deepseek-chat"),
            persona: PersonaConfig(
                inPlaceSelection: .preset(.medical),
                popupSelection: .custom,
                customText: "Senior backend engineer reviewing a PR",
                presetPrompts: ["medical": "Clinical style"]
            ),
            hotkeys: HotkeyConfig(
                inPlace: HotkeyBinding(keyCode: 12, modifiers: [.option]),
                popup: HotkeyBinding(keyCode: 13, modifiers: [.option])
            )
        )

        try store.save(saved)
        let loaded = store.load()
        #expect(loaded == saved)
        let json = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: fileURL)) as? [String: Any])
        let persona = try #require(json["persona"] as? [String: Any])
        #expect(Set(persona.keys) == ["inPlaceSelection", "popupSelection", "customText", "presetPrompts"])

        let dirAttrs = try FileManager.default.attributesOfItem(atPath: configDir.path)
        let fileAttrs = try FileManager.default.attributesOfItem(atPath: fileURL.path)
        let dirMode = (dirAttrs[.posixPermissions] as? NSNumber)?.uint16Value ?? 0
        let fileMode = (fileAttrs[.posixPermissions] as? NSNumber)?.uint16Value ?? 0

        #expect((dirMode & 0o777) == 0o700)
        #expect((fileMode & 0o777) == 0o600)
    }

    @Test("Default ConfigStore path points to ~/.option1/config.json")
    func defaultFilePath() {
        let expected = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".option1")
            .appendingPathComponent("config.json")
        #expect(ConfigStore.defaultFileURL == expected)
    }

    @Test("Migrates legacy ~/.smart1/config.json to ~/.option1/config.json without deleting legacy file")
    func migratesLegacyConfigSafely() throws {
        let tempRoot = FileManager.default.temporaryDirectory.appendingPathComponent("option1-mig-\(UUID().uuidString)")
        let legacyDir = tempRoot.appendingPathComponent(".smart1", isDirectory: true)
        let legacyURL = legacyDir.appendingPathComponent("config.json")
        let newDir = tempRoot.appendingPathComponent(".option1", isDirectory: true)
        let newURL = newDir.appendingPathComponent("config.json")
        try FileManager.default.createDirectory(at: legacyDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let legacyJSON = """
        {
          "api": { "apiKey": "sk-legacy-777", "baseURL": "https://api.deepseek.com/v1", "model": "deepseek-chat" }
        }
        """
        try Data(legacyJSON.utf8).write(to: legacyURL)

        let store = ConfigStore(fileURL: newURL, legacyFileURL: legacyURL)
        let migrated = store.load()
        #expect(migrated.api.apiKey == "sk-legacy-777")
        #expect(migrated.translation.direction == .auto)
        #expect(FileManager.default.fileExists(atPath: legacyURL.path))
        #expect(FileManager.default.fileExists(atPath: newURL.path))

        let fileAttrs = try FileManager.default.attributesOfItem(atPath: newURL.path)
        let fileMode = (fileAttrs[.posixPermissions] as? NSNumber)?.uint16Value ?? 0
        #expect((fileMode & 0o777) == 0o600)

        // Updating new config should never be overwritten by legacy on subsequent load
        var updated = migrated
        updated.api.apiKey = "sk-new-999"
        try store.save(updated)
        #expect(store.load().api.apiKey == "sk-new-999")
    }

    @Test("Existing malformed ~/.option1/config.json is never overwritten by legacy config")
    func malformedNewConfigIsNotOverwrittenByLegacy() throws {
        let tempRoot = FileManager.default.temporaryDirectory.appendingPathComponent("option1-malformed-\(UUID().uuidString)")
        let legacyDir = tempRoot.appendingPathComponent(".smart1", isDirectory: true)
        let legacyURL = legacyDir.appendingPathComponent("config.json")
        let newDir = tempRoot.appendingPathComponent(".option1", isDirectory: true)
        let newURL = newDir.appendingPathComponent("config.json")
        try FileManager.default.createDirectory(at: legacyDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: newDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        try Data("{\"api\":{\"apiKey\":\"sk-old\"}}".utf8).write(to: legacyURL)
        let malformedContent = "{ broken json"
        try Data(malformedContent.utf8).write(to: newURL)

        let store = ConfigStore(fileURL: newURL, legacyFileURL: legacyURL)
        #expect(store.load() == .default)
        #expect(try String(contentsOf: newURL, encoding: .utf8) == malformedContent)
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

    @Test("Legacy config preserves API key and custom hotkeys and migrates the selected style to popup")
    func legacyConfigPreservesAPIKeyAndHotkeys() throws {
        let tempRoot = FileManager.default.temporaryDirectory.appendingPathComponent("option1-legacy-\(UUID().uuidString)")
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
            "colloquial": { "keyCode": 12, "modifiers": 2 },
            "persona": { "keyCode": 17, "modifiers": 12 }
          },
          "persona": {
            "customText": "my custom prompt",
            "selection": { "preset": { "_0": "medical" } },
            "presetPrompts": { "medical": " my medical prompt ", "academic": "my paper prompt" }
          }
        }
        """
        try Data(legacyJSON.utf8).write(to: fileURL)

        let loaded = ConfigStore(fileURL: fileURL).load()
        #expect(loaded.api.apiKey == "sk-keep-me")
        #expect(loaded.persona.customText == "my custom prompt")
        #expect(loaded.persona.inPlaceSelection == .preset(.colloquial))
        #expect(loaded.persona.popupSelection == .preset(.medical))
        #expect(loaded.persona.presetPrompts == ["medical": " my medical prompt ", "academic": "my paper prompt"])
        #expect(loaded.persona.resolvedPopupMode == .persona(label: "医疗", instruction: " my medical prompt "))
        #expect(loaded.hotkeys.inPlace == HotkeyBinding(keyCode: 12, modifiers: [.option]))
        #expect(loaded.hotkeys.popup == HotkeyBinding(keyCode: 17, modifiers: [.control, .shift]))
        #expect(loaded.update.autoCheckEnabled == true)
        #expect(loaded.update.lastCheckDate == nil)
    }

    @Test("Either new style key takes precedence over legacy selection")
    func partialNewStyleSelections() throws {
        func decode(_ json: String) throws -> PersonaConfig {
            try JSONDecoder().decode(PersonaConfig.self, from: Data(json.utf8))
        }
        let inPlaceOnly = try decode(#"{"inPlaceSelection":{"custom":{}},"selection":{"custom":{}}}"#)
        #expect(inPlaceOnly == PersonaConfig(inPlaceSelection: .custom))
        let popupOnly = try decode(#"{"popupSelection":{"custom":{}},"selection":{"preset":{"_0":"academic"}}}"#)
        #expect(popupOnly == PersonaConfig(popupSelection: .custom))
        #expect(try decode(#"{"inPlaceSelection":null,"popupSelection":false,"selection":{"custom":{}}}"#) == .default)
        #expect(try decode(#"{"selection":{"custom":{}}}"#) == PersonaConfig(popupSelection: .custom))
        #expect(try decode(#"{"selection":{"custom":false}}"#) == .default)
        #expect(try decode("{}") == .default)
    }

    @Test("Removed and unknown presets fall back to formal", arguments: ["technical", "legal", "advertising", "unknown"])
    func legacyStyleFallback(rawValue: String) throws {
        let selection = #"{"preset":{"_0":"\#(rawValue)"}}"#
        let decoder = JSONDecoder()
        #expect(try decoder.decode(ActivePersonaSelection.self, from: Data(selection.utf8)) == .preset(.formal))
        let json = #"{"selection":\#(selection)}"#
        let persona = try decoder.decode(PersonaConfig.self, from: Data(json.utf8))
        #expect(persona.popupSelection == .preset(.formal))
        #expect(persona.inPlaceSelection == .preset(.colloquial))
    }

    @Test("The editor changes the selected prompt independently of both slot assignments")
    func editsAndResetsStyleLibrary() {
        var persona = PersonaConfig(inPlaceSelection: .preset(.medical), popupSelection: .custom)
        let selections = PersonaPreset.allCases.map(ActivePersonaSelection.preset) + [.custom]
        for selection in selections {
            let original = persona.editorText(for: selection)
            #expect(!persona.canResetPrompt(for: selection))
            persona.setEditorText(" edited ", for: selection)
            #expect(persona.editorText(for: selection) == " edited ")
            #expect(persona.canResetPrompt(for: selection))
            switch selection {
            case .preset(.colloquial):
                #expect(persona.resolvedMode(for: selection) == .colloquial(" edited "))
            case .preset(let preset):
                #expect(persona.resolvedMode(for: selection) == .persona(label: preset.displayName, instruction: " edited "))
            case .custom:
                #expect(persona.resolvedPopupMode == .persona(label: "自定义", instruction: "edited"))
            }
            persona.resetPrompt(for: selection)
            #expect(persona.editorText(for: selection) == original)
            #expect(!persona.canResetPrompt(for: selection))
        }
        #expect(persona.inPlaceSelection == .preset(.medical))
        #expect(persona.popupSelection == .custom)
        #expect(persona.resolvedInPlaceMode == .persona(label: "医疗", instruction: PersonaPreset.medical.instruction))
        #expect(persona.resolvedPopupMode == persona.resolvedColloquialMode)
    }

    @Test("UpdateConfig persists autoCheckEnabled, lastCheckDate and lastAttemptDate")
    func updateConfigPersists() throws {
        let tempRoot = FileManager.default.temporaryDirectory.appendingPathComponent("option1-upd-cfg-\(UUID().uuidString)")
        let fileURL = tempRoot.appendingPathComponent("config.json")
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let checkedAt = Date(timeIntervalSince1970: 1_765_000_000)
        let attemptedAt = checkedAt.addingTimeInterval(5 * 60 * 60)
        var config = AppConfig.default
        config.update = UpdateConfig(autoCheckEnabled: false, lastCheckDate: checkedAt, lastAttemptDate: attemptedAt)

        let store = ConfigStore(fileURL: fileURL)
        try store.save(config)
        let loaded = store.load()
        #expect(loaded.update.autoCheckEnabled == false)
        #expect(loaded.update.lastCheckDate == checkedAt)
        #expect(loaded.update.lastAttemptDate == attemptedAt)
    }

    @Test("UpdateConfig preserves the last successful check from legacy JSON")
    func legacyUpdateConfigWithoutAttemptDate() throws {
        let json = """
        { "autoCheckEnabled": false, "lastCheckDate": 780000000 }
        """
        let update = try JSONDecoder().decode(UpdateConfig.self, from: Data(json.utf8))

        #expect(update.autoCheckEnabled == false)
        #expect(update.lastCheckDate == Date(timeIntervalSinceReferenceDate: 780_000_000))
        #expect(update.lastAttemptDate == nil)
    }

    @Test("UIConfig defaults missing menuBarClickAction to openMainWindow while preserving explicit showQuickMenu")
    func menuBarClickActionDefaultAndBackwardCompatibility() throws {
        let missingFieldData = Data("{\"appearance\":\"light\"}".utf8)
        let decodedMissing = try JSONDecoder().decode(UIConfig.self, from: missingFieldData)
        #expect(decodedMissing.appearance == .light)
        #expect(decodedMissing.menuBarClickAction == .openMainWindow)

        let explicitQuickMenuData = Data("{\"menuBarClickAction\":\"showQuickMenu\"}".utf8)
        let decodedExplicit = try JSONDecoder().decode(UIConfig.self, from: explicitQuickMenuData)
        #expect(decodedExplicit.menuBarClickAction == .showQuickMenu)
        #expect(decodedExplicit.showMenuBarLanguageBadge == true)
    }

    @Test("Multilingual translation config persists, migrates legacy toEnglish, swaps conflicting native language, and falls back empty custom target")
    func multilingualConfigRoundTripAndCompatibility() throws {
        let legacyJSON = #"{"direction":"toEnglish","showCardOnReadOnly":false}"#
        let decodedLegacy = try JSONDecoder().decode(TranslationBehaviorConfig.self, from: Data(legacyJSON.utf8))
        #expect(decodedLegacy.direction == .toTarget)
        #expect(decodedLegacy.showCardOnReadOnly == false)
        #expect(decodedLegacy.nativeLanguage == .simplifiedChinese)
        #expect(decodedLegacy.targetLanguage == .preset(.english))

        var cfg = TranslationBehaviorConfig(
            nativeLanguage: .simplifiedChinese,
            targetLanguage: .preset(.cantonese),
            customTargetLanguage: "四川话",
            direction: .auto,
            showCardOnReadOnly: true
        )
        let encoded = try JSONEncoder().encode(cfg)
        let decoded = try JSONDecoder().decode(TranslationBehaviorConfig.self, from: encoded)
        #expect(decoded == cfg)
        #expect(decoded.resolvedTargetLanguage.displayName == "粤语")
        #expect(decoded.resolvedTargetLanguage.shortLabel == "粤")

        cfg.updateNativeLanguage(.cantonese)
        #expect(cfg.nativeLanguage == .cantonese)
        #expect(cfg.targetLanguage == .preset(.simplifiedChinese))

        var emptyCustom = TranslationBehaviorConfig(
            nativeLanguage: .simplifiedChinese,
            targetLanguage: .custom,
            customTargetLanguage: "   "
        )
        #expect(emptyCustom.resolvedTargetLanguage.isCustomFallback == true)
        #expect(emptyCustom.resolvedTargetLanguage.preset == .english)

        emptyCustom.customTargetLanguage = "泰语"
        #expect(emptyCustom.resolvedTargetLanguage.isCustomFallback == false)
        #expect(emptyCustom.resolvedTargetLanguage.displayName == "泰语")
        #expect(emptyCustom.resolvedTargetLanguage.shortLabel == "泰语")
        #expect(ResolvedTargetLanguage.makeCustomShortLabel(from: "Thai") == "TH")
    }

    @Test("Missing and conflicting targets normalize when decoding", arguments: [
        (#"{"nativeLanguage":"english"}"#, TranslationLanguage.english, TranslationLanguage.simplifiedChinese),
        (#"{"nativeLanguage":"english","targetLanguage":"english"}"#, .english, .simplifiedChinese),
        (#"{"nativeLanguage":"german","targetLanguage":"german"}"#, .german, .english)
    ])
    func decodedTargetAvoidsNativeLanguage(json: String, native: TranslationLanguage, target: TranslationLanguage) throws {
        let config = try JSONDecoder().decode(TranslationBehaviorConfig.self, from: Data(json.utf8))
        #expect(config.targetLanguage == .preset(target))
        #expect(config.nativeLanguage == native)
        #expect(config.quickTargetLanguages == TranslationLanguage.allCases.filter { $0 != native && $0.isQuickDefault })
        #expect(config.moreTargetLanguages == TranslationLanguage.allCases.filter { $0 != native && !$0.isQuickDefault })
    }
}

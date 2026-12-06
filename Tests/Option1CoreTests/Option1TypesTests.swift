import Testing
@testable import Option1Core

@Suite("Option1TypesTests")
struct Option1TypesTests {
    @Test("All 5 built-in persona presets expose Chinese display names and English instructions")
    func personaPresetsComplete() {
        let names = PersonaPreset.allCases.map(\.displayName)
        #expect(names == ["口语化", "书面", "计算机", "医疗", "学术"])
        for preset in PersonaPreset.allCases {
            #expect(!preset.instruction.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }

    @Test("All Option1Error variants produce non-empty Chinese HUD messages")
    func errorHudMessagesNonEmpty() {
        let samples: [Option1Error] = [
            .missingAPIKey,
            .missingAccessibilityPermission,
            .emptyInput,
            .focusChanged,
            .hotkeyRegistrationFailed(""),
            .apiError(statusCode: 401, message: "Unauthorized"),
            .networkFailure("timeout"),
            .invalidResponse
        ]
        for err in samples {
            #expect(!err.hudMessage.isEmpty)
        }
    }

    @Test("TranslationMode HUD label uses 口语 or trimmed persona label")
    func translationModeHudLabels() {
        #expect(TranslationMode.colloquial().hudLabel == "口语")
        #expect(TranslationMode.persona(label: " 计算机 ", instruction: "...").hudLabel == "计算机")
        #expect(TranslationMode.persona(label: "   ", instruction: "...").hudLabel == "自定义")
    }

    @Test("Built-in languages expose distinct raw values, display names, and short labels")
    func translationLanguagesComplete() {
        #expect(TranslationLanguage.allCases.count == 10)
        #expect(TranslationLanguage.cantonese.displayName == "粤语")
        #expect(TranslationLanguage.cantonese.shortLabel == "粤")
        #expect(TranslationLanguage.japanese.shortLabel == "日")
        #expect(TranslationLanguage.korean.shortLabel == "韩")
        #expect(TranslationLanguage.fallbackTarget(avoiding: .english) == .simplifiedChinese)
        #expect(TranslationLanguage.fallbackTarget(avoiding: .simplifiedChinese) == .english)
    }

    @Test("Custom names collapse whitespace, remove controls and preserve whole characters at the limit")
    func customNameSanitization() {
        let prefix = "A B" + String(repeating: "语", count: 16)
        let target = ResolvedTargetLanguage.resolve(
            choice: .custom, customName: " \tA\u{0}\r\n  B" + String(repeating: "语", count: 16) + "👩‍💻X",
            nativeLanguage: .english
        )
        #expect(target.displayName == prefix + "👩‍💻")
        #expect(target.promptName == target.displayName)

        let blank = ResolvedTargetLanguage.resolve(choice: .custom, customName: "\u{7}\n", nativeLanguage: .english)
        #expect(blank.isCustomFallback)
        #expect(blank.preset == .simplifiedChinese)
    }

    @Test("A live custom name can be typed one word at a time")
    func editingCustomName() {
        let firstWord = ResolvedTargetLanguage.sanitizeCustomName("  Old  ", preservingTrailingSpace: true)
        #expect(firstWord == "Old ")
        #expect(ResolvedTargetLanguage.sanitizeCustomName(firstWord) == "Old")
        #expect(ResolvedTargetLanguage.sanitizeCustomName(firstWord + "French") == "Old French")
    }
}

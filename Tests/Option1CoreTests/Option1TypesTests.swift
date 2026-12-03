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
}

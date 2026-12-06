import Foundation
import Testing
@testable import Option1Core

@Suite("PromptBuilderTests")
struct PromptBuilderTests {
    @Test("Both directions include the same silent correction and filler rule", arguments: TranslationDirection.allCases)
    func globalCleanupRule(direction: TranslationDirection) {
        let input = "嗯，那个，明天见。"
        let messages = PromptBuilder.buildMessages(for: input, mode: .colloquial(), direction: direction)
        let rule = """
        4. Silently infer and correct obvious typos, homophone mistakes, or speech-to-text errors from context. Omit meaningless filler words and verbal disfluencies (e.g. "嗯", "呃", "那个", "就是说", "uh", "um"), while preserving genuine tone and emotional nuance.
        """
        #expect(messages[0].content.components(separatedBy: .newlines).contains(rule))
        #expect(messages[0].content.contains("Target style:"))
        #expect(!messages[0].content.localizedCaseInsensitiveContains("persona"))
        #expect(messages[1].content == input)
    }

    @Test("Colloquial mode builds lively US/UK spoken prompt with recognized Chinese loan expressions")
    func colloquialPrompt() {
        let messages = PromptBuilder.buildMessages(for: "等会一起吃个饭？", mode: .colloquial())
        #expect(messages.count == 2)
        #expect(messages[0].role == "system")
        #expect(messages[0].content.contains("口语"))
        #expect(messages[0].content.localizedCaseInsensitiveContains("no zuo no die"))
        #expect(messages[0].content.localizedCaseInsensitiveContains("niubility"))
        #expect(messages[0].content.localizedCaseInsensitiveContains("ONLY"))
        #expect(messages[0].content.localizedCaseInsensitiveContains("URL"))
        #expect(messages[1].role == "user")
        #expect(messages[1].content == "等会一起吃个饭？")
    }

    @Test("Edited colloquial instruction overrides default colloquial prompt")
    func editedColloquialPrompt() {
        let customColloquial = "Casual everyday English, avoid heavy slang like whatcha."
        let messages = PromptBuilder.buildMessages(for: "在干嘛", mode: .colloquial(customColloquial))
        #expect(messages[0].content.contains(customColloquial))
    }

    @Test("Every built-in persona preset injects its distinct instruction into the system prompt")
    func allPresetPrompts() {
        var prompts = Set<String>()
        for preset in PersonaPreset.allCases {
            let mode = TranslationMode.persona(label: preset.displayName, instruction: preset.instruction)
            let messages = PromptBuilder.buildMessages(for: "测试文本", mode: mode)
            #expect(messages[0].content.contains(preset.instruction))
            prompts.insert(messages[0].content)
        }
        #expect(prompts.count == PersonaPreset.allCases.count)
    }

    @Test("Custom persona instruction is embedded directly and blank custom falls back cleanly")
    func customPersonaAndFallback() {
        let custom = "Speak like a concise Silicon Valley staff engineer reviewing a PR."
        let customMessages = PromptBuilder.buildMessages(
            for: "这里会有竞态条件",
            mode: .persona(label: "自定义", instruction: custom)
        )
        #expect(customMessages[0].content.contains(custom))

        let blankMessages = PromptBuilder.buildMessages(
            for: "你好",
            mode: .persona(label: "自定义", instruction: "   \n  ")
        )
        #expect(blankMessages[0].content.contains("口语"))
    }

    @Test("Auto direction instructs bilingual Chinese-to-English and English-to-Simplified-Chinese translation")
    func autoDirectionBilingualPrompt() {
        let messages = PromptBuilder.buildMessages(
            for: "This cleanly decouples config from state.",
            mode: .colloquial(),
            direction: .auto
        )
        #expect(messages[0].content.localizedCaseInsensitiveContains("Simplified Chinese"))
        #expect(messages[0].content.localizedCaseInsensitiveContains("English"))
        #expect(messages[0].content.localizedCaseInsensitiveContains("ONLY"))
    }

    @Test("To-English direction keeps strict English-only output rules")
    func toEnglishDirectionPrompt() {
        let messages = PromptBuilder.buildMessages(
            for: "Hello there",
            mode: .colloquial(),
            direction: .toEnglish
        )
        #expect(messages[0].content.localizedCaseInsensitiveContains("ONLY the final English translation"))
        #expect(!messages[0].content.localizedCaseInsensitiveContains("Simplified Chinese"))
    }
}

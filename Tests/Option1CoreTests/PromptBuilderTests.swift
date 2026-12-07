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

    @Test("To-target direction keeps strict target-language-only output rules")
    func toTargetDirectionPrompt() {
        let messages = PromptBuilder.buildMessages(
            for: "Hello there",
            mode: .colloquial(),
            direction: .toTarget,
            nativeLanguage: .simplifiedChinese,
            targetLanguage: .english
        )
        #expect(messages[0].content.localizedCaseInsensitiveContains("natural, idiomatic English"))
        #expect(messages[0].content.localizedCaseInsensitiveContains("ONLY the final translation"))
        #expect(!messages[0].content.localizedCaseInsensitiveContains("Simplified Chinese"))
    }

    @Test("Cantonese with Chinese native includes vernacular Cantonese detection and character rules")
    func cantoneseAutoPrompt() {
        let cantonese = ResolvedTargetLanguage.resolve(
            choice: .preset(.cantonese),
            customName: "",
            nativeLanguage: .simplifiedChinese
        )
        let messages = PromptBuilder.buildMessages(
            for: "你吃饭了吗",
            mode: .colloquial(),
            direction: .auto,
            nativeLanguage: .simplifiedChinese,
            targetLanguage: cantonese
        )
        #expect(messages[0].content.contains("Cantonese"))
        #expect(messages[0].content.contains("唔、咗、喺、畀"))
        #expect(messages[0].content.contains("Mandarin / Written Chinese"))
        #expect(messages[0].content.contains("Simplified Chinese"))
    }

    @Test("Non-Chinese native and custom target language build accurate prompts")
    func nonChineseNativeAndCustomTargetPrompt() {
        let japanese = ResolvedTargetLanguage.resolve(
            choice: .preset(.japanese),
            customName: "",
            nativeLanguage: .english
        )
        let enJa = PromptBuilder.buildMessages(
            for: "Good morning",
            mode: .persona(label: "书面", instruction: PersonaPreset.formal.instruction),
            direction: .auto,
            nativeLanguage: .english,
            targetLanguage: japanese
        )
        #expect(enJa[0].content.contains("Native language: English"))
        #expect(enJa[0].content.contains("Target language: Japanese"))
        #expect(enJa[0].content.contains("or any other language"))

        let custom = ResolvedTargetLanguage.resolve(
            choice: .custom,
            customName: "四川话",
            nativeLanguage: .simplifiedChinese
        )
        let customMsg = PromptBuilder.buildMessages(
            for: "今天很开心",
            mode: .colloquial(),
            direction: .toTarget,
            nativeLanguage: .simplifiedChinese,
            targetLanguage: custom
        )
        #expect(customMsg[0].content.contains("Target language: 四川话"))
    }

    @Test("Prompt receives only the cleaned twenty-character target name")
    func sanitizedCustomTargetPrompt() {
        let expected = "Old " + String(repeating: "文", count: 16)
        let target = ResolvedTargetLanguage.resolve(
            choice: .custom, customName: "Old\r\n\t\u{7}" + String(repeating: "文", count: 16) + "EXCESS",
            nativeLanguage: .english
        )
        let prompt = PromptBuilder.buildMessages(for: "Hello", mode: .colloquial(), targetLanguage: target)[0].content
        #expect(prompt.components(separatedBy: .newlines).contains("Target language: " + expected))
        #expect(!prompt.contains("EXCESS"))
    }

    @Test("Custom dialect target enforces strict language priority over legacy English style prompts", arguments: TranslationDirection.allCases)
    func customDialectOverridesEnglishStylePrompt(direction: TranslationDirection) {
        let legacyEnglishStyle = "地道、松弛的美式/英式日常聊天口语（如 \"What'd you have for dinner?\"）。"
        let sichuan = ResolvedTargetLanguage.resolve(
            choice: .custom,
            customName: "四川",
            nativeLanguage: .simplifiedChinese
        )
        let messages = PromptBuilder.buildMessages(
            for: "你今晚吃的啥子?",
            mode: .colloquial(legacyEnglishStyle),
            direction: direction,
            nativeLanguage: .simplifiedChinese,
            targetLanguage: sichuan
        )
        let system = messages[0].content
        #expect(system.contains("Target language: 四川"))
        #expect(system.contains("regional dialect, or writing style"))
        #expect(system.contains("purely as tone/register guidance"))
        #expect(system.contains("no clarifying questions"))
        if direction == .auto {
            #expect(system.contains("NEVER switch to any third language"))
        } else {
            #expect(system.contains("NEVER switch to any other language"))
        }
    }

    @Test("Preset non-English target also prevents style prompt from overriding output language")
    func presetTargetOverridesEnglishStylePrompt() {
        let legacyFormalEnglish = "正式、得体的书面及商务英语。"
        let japanese = ResolvedTargetLanguage.resolve(
            choice: .preset(.japanese),
            customName: "",
            nativeLanguage: .simplifiedChinese
        )
        let messages = PromptBuilder.buildMessages(
            for: "明天见",
            mode: .persona(label: "书面", instruction: legacyFormalEnglish),
            direction: .auto,
            nativeLanguage: .simplifiedChinese,
            targetLanguage: japanese
        )
        let system = messages[0].content
        #expect(system.contains("Target language: Japanese"))
        #expect(system.contains("NEVER switch to any third language"))
        #expect(system.contains("purely as tone/register guidance"))
    }
}

import Foundation

public struct PromptMessage: Codable, Equatable, Sendable {
    public let role: String
    public let content: String

    public init(role: String, content: String) {
        self.role = role
        self.content = content
    }
}

public enum PromptBuilder {
    private static let cleanupRule = """
    4. Silently infer and correct obvious typos, homophone mistakes, or speech-to-text errors from context. Omit meaningless filler words and verbal disfluencies (e.g. "嗯", "呃", "那个", "就是说", "uh", "um"), while preserving genuine tone and emotional nuance.
    """

    public static func buildMessages(
        for text: String,
        mode: TranslationMode,
        direction: TranslationDirection = .toEnglish
    ) -> [PromptMessage] {
        let defaultColloquial = PersonaPreset.colloquial.instruction
        let styleInstruction: String
        switch mode {
        case .colloquial(let customInstruction):
            let trimmed = (customInstruction ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            styleInstruction = trimmed.isEmpty ? defaultColloquial : trimmed
        case .persona(_, let instruction):
            let trimmed = instruction.trimmingCharacters(in: .whitespacesAndNewlines)
            styleInstruction = trimmed.isEmpty ? defaultColloquial : trimmed
        }

        let systemPrompt: String
        switch direction {
        case .toEnglish:
            systemPrompt = """
            You are a direct, high-accuracy English translator.
            Target style:
            \(styleInstruction)

            Rules:
            1. Output ONLY the final English translation — no explanations, no preambles, no surrounding quotation marks unless they appear in the original text, and no Markdown code fences unless present in the original text.
            2. Preserve inline code, technical identifiers, variable names, file paths, URLs, numbers, and paragraph/line breaks accurately.
            3. If the input is already in English, lightly polish it to match the target style without adding commentary.
            \(cleanupRule)
            """
        case .auto:
            systemPrompt = """
            You are a direct, high-accuracy bilingual translator between Chinese and English.
            Target style:
            \(styleInstruction)

            Rules:
            1. Detect the dominant language of the input:
               - If the input is primarily Chinese (or mixed Chinese-English), translate it into natural English matching the target style.
               - If the input is primarily English, translate it into natural, idiomatic Simplified Chinese matching the register and tone of the target style.
            2. Output ONLY the final translation — no explanations, no preambles, no surrounding quotation marks unless they appear in the original text, and no Markdown code fences unless present in the original text.
            3. Preserve inline code, technical identifiers, variable names, file paths, URLs, numbers, and paragraph/line breaks accurately.
            \(cleanupRule)
            """
        }

        return [
            PromptMessage(role: "system", content: systemPrompt),
            PromptMessage(role: "user", content: text)
        ]
    }
}

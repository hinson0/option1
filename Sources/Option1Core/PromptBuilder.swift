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
        direction: TranslationDirection = .toTarget,
        nativeLanguage: TranslationLanguage = .simplifiedChinese,
        targetLanguage: ResolvedTargetLanguage = .english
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

        let targetPrompt = targetLanguage.promptName
        let nativePrompt = nativeLanguage.promptName
        let isCustomTarget = targetLanguage.preset == nil
        let targetRole = isCustomTarget
            ? "\"\(targetPrompt)\" (the target language, regional dialect, or writing style specified by the user)"
            : targetPrompt

        let systemPrompt: String
        switch direction {
        case .toTarget:
            systemPrompt = """
            You are a direct, high-accuracy translator specializing in \(targetRole).
            Target language: \(targetPrompt)
            Target style:
            \(styleInstruction)

            Rules:
            1. Translate the input into natural, idiomatic \(targetPrompt) matching the tone and register of the target style. Strictly output in \(targetPrompt) — NEVER switch to any other language even if "Target style" mentions another language or contains examples in another language (treat "Target style" purely as tone/register guidance). Output ONLY the final translation (even for fragments) — no explanations, no preambles, no clarifying questions, no surrounding quotation marks unless they appear in the original text, and no Markdown code fences unless present in the original text.
            2. Preserve inline code, technical identifiers, variable names, file paths, URLs, numbers, and paragraph/line breaks accurately.
            3. If the input is already in \(targetPrompt), lightly polish it to match the target style without adding commentary.
            \(cleanupRule)
            """
        case .auto:
            let detectionRule: String
            if targetLanguage.isCantonese && nativeLanguage.isChineseStandard {
                detectionRule = """
                1. Detect the dominant language / variety of the input:
                   - If the input is written in standard Mandarin / Written Chinese (or mixed Mandarin and Cantonese), translate it into natural, idiomatic \(targetPrompt) matching the tone and register of the target style.
                   - Otherwise (if the input is primarily vernacular Cantonese or any non-Chinese language), translate it into natural, idiomatic \(nativePrompt) matching the register and tone of the target style.
                """
            } else if isCustomTarget {
                detectionRule = """
                1. Detect the dominant language, dialect, or variety of the input (interpreting "\(targetPrompt)" as the target language, regional dialect, or writing style):
                   - If the input is primarily standard \(nativePrompt) (or mixed \(nativePrompt) and \(targetPrompt)), translate it into natural, idiomatic \(targetPrompt) matching the tone and register of the target style.
                   - Otherwise (if the input is primarily \(targetPrompt) or any other language), translate it into natural, idiomatic \(nativePrompt) matching the register and tone of the target style.
                """
            } else {
                detectionRule = """
                1. Detect the dominant language of the input:
                   - If the input is primarily \(nativePrompt) (or mixed \(nativePrompt) and \(targetPrompt)), translate it into natural, idiomatic \(targetPrompt) matching the tone and register of the target style.
                   - Otherwise (if the input is primarily \(targetPrompt) or any other language), translate it into natural, idiomatic \(nativePrompt) matching the register and tone of the target style.
                """
            }

            systemPrompt = """
            You are a direct, high-accuracy bilingual translator between \(nativePrompt) and \(targetRole).
            Native language: \(nativePrompt)
            Target language: \(targetPrompt)
            Target style:
            \(styleInstruction)

            Rules:
            \(detectionRule)
            2. Strictly output in \(targetPrompt) or \(nativePrompt) per Rule 1 — NEVER switch to any third language even if "Target style" mentions another language or contains examples in another language (treat "Target style" purely as tone/register guidance). Output ONLY the final translation (even for fragments) — no explanations, no preambles, no clarifying questions, no surrounding quotation marks unless they appear in the original text, and no Markdown code fences unless present in the original text.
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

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
    public static func buildMessages(for text: String, mode: TranslationMode) -> [PromptMessage] {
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

        let systemPrompt = """
        You are a direct, high-accuracy English translator.
        Target style / persona:
        \(styleInstruction)

        Rules:
        1. Output ONLY the final English translation — no explanations, no preambles, no surrounding quotation marks unless they appear in the original text, and no Markdown code fences unless present in the original text.
        2. Preserve inline code, technical identifiers, variable names, file paths, URLs, numbers, and paragraph/line breaks accurately.
        3. If the input is already in English, lightly polish it to match the target style without adding commentary.
        """

        return [
            PromptMessage(role: "system", content: systemPrompt),
            PromptMessage(role: "user", content: text)
        ]
    }
}

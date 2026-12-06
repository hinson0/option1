using System.Text.Json.Serialization;

namespace Option1.Core;

public sealed record PromptMessage(
    [property: JsonPropertyName("role")] string Role,
    [property: JsonPropertyName("content")] string Content);

public static class PromptBuilder
{
    private const string CleanupRule = """4. Silently infer and correct obvious typos, homophone mistakes, or speech-to-text errors from context. Omit meaningless filler words and verbal disfluencies (e.g. "嗯", "呃", "那个", "就是说", "uh", "um"), while preserving genuine tone and emotional nuance.""";

    public static IReadOnlyList<PromptMessage> BuildMessages(
        string text,
        TranslationMode mode,
        TranslationDirection direction = TranslationDirection.ToEnglish)
    {
        var defaultColloquial = PersonaPreset.Colloquial.DefaultInstruction();
        var styleInstruction = mode switch
        {
            TranslationMode.Colloquial c => string.IsNullOrWhiteSpace(c.CustomInstruction)
                ? defaultColloquial
                : c.CustomInstruction.Trim(),
            TranslationMode.Persona p => string.IsNullOrWhiteSpace(p.Instruction)
                ? defaultColloquial
                : p.Instruction.Trim(),
            _ => defaultColloquial
        };

        var systemPrompt = direction switch
        {
            TranslationDirection.ToEnglish => $"""
                You are a direct, high-accuracy English translator.
                Target style:
                {styleInstruction}

                Rules:
                1. Output ONLY the final English translation — no explanations, no preambles, no surrounding quotation marks unless they appear in the original text, and no Markdown code fences unless present in the original text.
                2. Preserve inline code, technical identifiers, variable names, file paths, URLs, numbers, and paragraph/line breaks accurately.
                3. If the input is already in English, lightly polish it to match the target style without adding commentary.
                {CleanupRule}
                """,
            TranslationDirection.Auto => $"""
                You are a direct, high-accuracy bilingual translator between Chinese and English.
                Target style:
                {styleInstruction}

                Rules:
                1. Detect the dominant language of the input:
                   - If the input is primarily Chinese (or mixed Chinese-English), translate it into natural English matching the target style.
                   - If the input is primarily English, translate it into natural, idiomatic Simplified Chinese matching the register and tone of the target style.
                2. Output ONLY the final translation — no explanations, no preambles, no surrounding quotation marks unless they appear in the original text, and no Markdown code fences unless present in the original text.
                3. Preserve inline code, technical identifiers, variable names, file paths, URLs, numbers, and paragraph/line breaks accurately.
                {CleanupRule}
                """,
            _ => throw new ArgumentOutOfRangeException(nameof(direction), direction, null)
        };

        return
        [
            new PromptMessage("system", systemPrompt),
            new PromptMessage("user", text)
        ];
    }
}

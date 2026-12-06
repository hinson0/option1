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
        TranslationDirection direction = TranslationDirection.ToTarget,
        TranslationLanguage nativeLanguage = TranslationLanguage.SimplifiedChinese,
        ResolvedTargetLanguage? targetLanguage = null)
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

        var resolvedTarget = targetLanguage ?? ResolvedTargetLanguage.English;
        var targetPrompt = resolvedTarget.PromptName;
        var nativePrompt = nativeLanguage.PromptName();

        string systemPrompt;
        if (direction == TranslationDirection.ToTarget)
        {
            systemPrompt = $"""
                You are a direct, high-accuracy translator specializing in {targetPrompt}.
                Target language: {targetPrompt}
                Target style:
                {styleInstruction}

                Rules:
                1. Translate the input into natural, idiomatic {targetPrompt} matching the target style. Output ONLY the final translation — no explanations, no preambles, no surrounding quotation marks unless they appear in the original text, and no Markdown code fences unless present in the original text.
                2. Preserve inline code, technical identifiers, variable names, file paths, URLs, numbers, and paragraph/line breaks accurately.
                3. If the input is already in {targetPrompt}, lightly polish it to match the target style without adding commentary.
                {CleanupRule}
                """;
        }
        else if (direction == TranslationDirection.Auto)
        {
            var detectionRule = resolvedTarget.IsCantonese && nativeLanguage.IsChineseStandard()
                ? $"""
                    1. Detect the dominant language / variety of the input:
                       - If the input is written in standard Mandarin / Written Chinese (or mixed Mandarin and Cantonese), translate it into natural, idiomatic {targetPrompt} matching the target style.
                       - Otherwise (if the input is primarily vernacular Cantonese or any non-Chinese language), translate it into natural, idiomatic {nativePrompt} matching the register and tone of the target style.
                    """
                : $"""
                    1. Detect the dominant language of the input:
                       - If the input is primarily {nativePrompt} (or mixed {nativePrompt} and {targetPrompt}), translate it into natural, idiomatic {targetPrompt} matching the target style.
                       - Otherwise (if the input is primarily {targetPrompt} or any other language), translate it into natural, idiomatic {nativePrompt} matching the register and tone of the target style.
                    """;

            systemPrompt = $"""
                You are a direct, high-accuracy bilingual translator between {nativePrompt} and {targetPrompt}.
                Native language: {nativePrompt}
                Target language: {targetPrompt}
                Target style:
                {styleInstruction}

                Rules:
                {detectionRule}
                2. Output ONLY the final translation — no explanations, no preambles, no surrounding quotation marks unless they appear in the original text, and no Markdown code fences unless present in the original text.
                3. Preserve inline code, technical identifiers, variable names, file paths, URLs, numbers, and paragraph/line breaks accurately.
                {CleanupRule}
                """;
        }
        else
        {
            throw new ArgumentOutOfRangeException(nameof(direction), direction, null);
        }

        return
        [
            new PromptMessage("system", systemPrompt),
            new PromptMessage("user", text)
        ];
    }
}

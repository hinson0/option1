using System.Text.Json.Serialization;
using System.Text.RegularExpressions;

namespace Option1.Core;

public sealed record PromptMessage(
    [property: JsonPropertyName("role")] string Role,
    [property: JsonPropertyName("content")] string Content);

public static class PromptBuilder
{
    private const string CleanupRule = """4. Silently infer and correct obvious typos, homophone mistakes, or speech-to-text errors from context. Omit meaningless filler words and verbal disfluencies (e.g. "嗯", "呃", "那个", "就是说", "uh", "um"), while preserving genuine tone and emotional nuance.""";

    private static readonly Regex EnglishExampleParenRegex = new(
        @"（如\s*""[^）]*""[^）]*）",
        RegexOptions.Compiled);

    private static readonly (string Old, string New)[] NonEnglishStyleReplacements =
    [
        ("地道、松弛的美式/英式日常聊天口语", "地道、松弛的日常聊天口语"),
        ("美式/英式日常聊天口语", "日常聊天口语"),
        ("不要死板教科书英语", "不要死板教科书腔"),
        ("书面及商务英语", "书面及商务表达"),
        ("商务英语", "商务表达"),
        ("软件工程英文", "软件工程专业表达"),
        ("生物医学英文", "生物医学专业表达"),
        ("学术英文", "学术表达"),
        ("英文", "目标语言"),
        ("英语", "目标语言")
    ];

    private static readonly HashSet<char> ChineseLanguageSuffixes =
    [
        '语', '文', '话', '腔', '体', '风', '言', '式', '词', '诗', '白', '调', '俚'
    ];

    private static bool IsCustomEnglishTarget(string name) =>
        name.Contains("english", StringComparison.OrdinalIgnoreCase)
        || name.Contains("英语", StringComparison.Ordinal)
        || name.Contains("英文", StringComparison.Ordinal)
        || string.Equals(name, "en", StringComparison.OrdinalIgnoreCase);

    private static bool LooksLikeBareChinesePlaceName(string name)
    {
        if (name.Length is < 2 or > 8) return false;
        foreach (var ch in name)
        {
            if (ch < '\u4E00' || ch > '\u9FFF') return false;
        }
        return !ChineseLanguageSuffixes.Contains(name[^1]);
    }

    private static string SanitizeStyleInstructionForNonEnglish(string style)
    {
        var text = EnglishExampleParenRegex.Replace(style, string.Empty);
        var filteredLines = text
            .ReplaceLineEndings("\n")
            .Split('\n')
            .Where(line =>
                !line.Contains("no zuo no die", StringComparison.OrdinalIgnoreCase)
                && !line.Contains("niubility", StringComparison.OrdinalIgnoreCase)
                && !line.Contains("译为英语时", StringComparison.Ordinal));
        text = string.Join("\n", filteredLines);

        foreach (var (oldText, newText) in NonEnglishStyleReplacements)
        {
            text = text.Replace(oldText, newText, StringComparison.Ordinal);
        }

        var trimmed = text.Trim();
        return string.IsNullOrEmpty(trimmed) ? "自然、地道的表达。" : trimmed;
    }

    public static IReadOnlyList<PromptMessage> BuildMessages(
        string text,
        TranslationMode mode,
        TranslationDirection direction = TranslationDirection.ToTarget,
        TranslationLanguage nativeLanguage = TranslationLanguage.SimplifiedChinese,
        ResolvedTargetLanguage? targetLanguage = null)
    {
        var defaultColloquial = PersonaPreset.Colloquial.DefaultInstruction();
        var rawStyleInstruction = mode switch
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
        var isCustomTarget = resolvedTarget.Preset is null;
        var isEnglishInPair = (direction == TranslationDirection.Auto && nativeLanguage == TranslationLanguage.English)
            || resolvedTarget.IsEnglish
            || (isCustomTarget && IsCustomEnglishTarget(targetPrompt));

        var styleInstruction = isEnglishInPair
            ? rawStyleInstruction
            : SanitizeStyleInstructionForNonEnglish(rawStyleInstruction);

        var isBareChinesePlace = isCustomTarget
            && nativeLanguage.IsChineseStandard()
            && LooksLikeBareChinesePlaceName(targetPrompt);
        var effectiveTarget = isBareChinesePlace
            ? $"{targetPrompt}话（{targetPrompt}地道方言）"
            : targetPrompt;
        var targetRole = isBareChinesePlace
            ? effectiveTarget
            : isCustomTarget
                ? $"\"{targetPrompt}\" (the target language, regional dialect, or writing style specified by the user)"
                : targetPrompt;

        var forbidEnglishClause = isEnglishInPair
            ? string.Empty
            : "\n   - NEVER output English (English is NOT part of the active language pair).";

        string systemPrompt;
        if (direction == TranslationDirection.ToTarget)
        {
            var dialectPreservation = isCustomTarget && nativeLanguage.IsChineseStandard()
                ? $" Use genuine local vocabulary, phrasing, and particles of {effectiveTarget} — do NOT flatten a regional dialect back into standard Mandarin even under a formal style, and keep factual meaning and proper nouns in the source text faithful."
                : string.Empty;

            systemPrompt = $"""
                You are a direct, high-accuracy translator specializing in {targetRole}.
                Target language: {targetPrompt}
                Target style:
                {styleInstruction}

                Rules:
                1. Translate the input into natural, idiomatic {effectiveTarget} matching the tone and register of the target style.{dialectPreservation}
                   - Strictly output in {effectiveTarget}.{forbidEnglishClause}
                   - Treat "Target style" strictly as tone/register guidance; never let style wording override the output language.
                   - Output ONLY the final translation (even for fragments) — no explanations, no preambles, no clarifying questions, no surrounding quotation marks unless they appear in the original text, and no Markdown code fences unless present in the original text.
                2. Preserve inline code, technical identifiers, variable names, file paths, URLs, numbers, and paragraph/line breaks accurately.
                3. If the input is already in {effectiveTarget}, lightly polish it to match the target style without adding commentary.
                {CleanupRule}
                """;
        }
        else if (direction == TranslationDirection.Auto)
        {
            string detectionRule;
            if (resolvedTarget.IsCantonese && nativeLanguage.IsChineseStandard())
            {
                detectionRule = $"""
                    1. Detect the dominant language / variety of the input:
                       - If the input is written in standard Mandarin / Written Chinese (or mixed Mandarin and Cantonese), translate it into natural, idiomatic {targetPrompt} matching the tone and register of the target style.
                       - Otherwise (if the input is primarily vernacular Cantonese or any non-Chinese language), translate it into natural, idiomatic {nativePrompt} matching the register and tone of the target style.
                    """;
            }
            else if (isCustomTarget)
            {
                var dialectGuidance = nativeLanguage.IsChineseStandard()
                    ? $" Use genuine local vocabulary, phrasing, and particles of {effectiveTarget} — do NOT flatten a regional dialect back into standard Mandarin even under a formal style, and keep factual meaning and proper nouns in the source text faithful."
                    : string.Empty;
                detectionRule = $"""
                    1. Detect the dominant language, dialect, or variety of the input:
                       - If the input is primarily standard {nativePrompt} (or mixed {nativePrompt} and {effectiveTarget}), translate it into authentic, idiomatic {effectiveTarget} matching the tone and register of the target style.{dialectGuidance}
                       - Otherwise (if the input is primarily {effectiveTarget} or any other language), translate it into natural, idiomatic {nativePrompt} matching the register and tone of the target style.
                    """;
            }
            else
            {
                detectionRule = $"""
                    1. Detect the dominant language of the input:
                       - If the input is primarily {nativePrompt} (or mixed {nativePrompt} and {targetPrompt}), translate it into natural, idiomatic {targetPrompt} matching the tone and register of the target style.
                       - Otherwise (if the input is primarily {targetPrompt} or any other language), translate it into natural, idiomatic {nativePrompt} matching the register and tone of the target style.
                    """;
            }

            systemPrompt = $"""
                You are a direct, high-accuracy bilingual translator between {nativePrompt} and {targetRole}.
                Native language: {nativePrompt}
                Target language: {targetPrompt}
                Target style:
                {styleInstruction}

                Rules:
                {detectionRule}
                2. STRICT OUTPUT LANGUAGE LOCK:
                   - Output ONLY in {effectiveTarget} or {nativePrompt} according to Rule 1.{forbidEnglishClause}
                   - Treat "Target style" strictly as tone/register guidance; never let style wording override the output language.
                   - Output ONLY the final translation (even for fragments) — no explanations, no preambles, no clarifying questions, no surrounding quotation marks unless they appear in the original text, and no Markdown code fences unless present in the original text.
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

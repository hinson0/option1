using Option1.Core;
using Xunit;

namespace Option1.Core.Tests;

public sealed class PromptBuilderTests
{
    [Fact]
    public void BuildMessagesToTargetIncludesStyleAndRules()
    {
        var messages = PromptBuilder.BuildMessages("你好世界", new TranslationMode.Colloquial(), TranslationDirection.ToTarget);

        Assert.Equal(2, messages.Count);
        Assert.Equal("system", messages[0].Role);
        Assert.Contains("Target language: English", messages[0].Content);
        Assert.Contains("no zuo no die", messages[0].Content);
        Assert.Equal("user", messages[1].Role);
        Assert.Equal("你好世界", messages[1].Content);
    }

    [Fact]
    public void BuildMessagesAutoDirectionSupportsBilingualChineseAndEnglish()
    {
        var mode = new TranslationMode.Persona("计算机", "Precise software engineering style.");
        var messages = PromptBuilder.BuildMessages("Rate limiter", mode, TranslationDirection.Auto);

        Assert.Equal("system", messages[0].Role);
        Assert.Contains("bilingual translator between Simplified Chinese and English", messages[0].Content);
        Assert.Contains("Simplified Chinese", messages[0].Content);
        Assert.Contains("Precise software engineering style.", messages[0].Content);
        Assert.Equal("Rate limiter", messages[1].Content);
    }

    [Fact]
    public void BuildMessagesCantoneseIncludesVernacularRulesAndCustomTargetWorks()
    {
        var cantonese = ResolvedTargetLanguage.Resolve(
            new TargetLanguageChoice.Preset(TranslationLanguage.Cantonese),
            "",
            TranslationLanguage.SimplifiedChinese);
        var messages = PromptBuilder.BuildMessages(
            "你吃饭了吗",
            new TranslationMode.Colloquial(),
            TranslationDirection.Auto,
            TranslationLanguage.SimplifiedChinese,
            cantonese);

        Assert.Contains("Cantonese", messages[0].Content);
        Assert.Contains("唔、咗、喺、畀", messages[0].Content);
        Assert.Contains("Mandarin / Written Chinese", messages[0].Content);

        var custom = ResolvedTargetLanguage.Resolve(
            TargetLanguageChoice.Custom.Instance,
            "四川话",
            TranslationLanguage.SimplifiedChinese);
        var customMessages = PromptBuilder.BuildMessages(
            "今天很开心",
            new TranslationMode.Colloquial(),
            TranslationDirection.ToTarget,
            TranslationLanguage.SimplifiedChinese,
            custom);
        Assert.Contains("Target language: 四川话", customMessages[0].Content);
    }

    [Theory]
    [InlineData(TranslationDirection.ToTarget)]
    [InlineData(TranslationDirection.Auto)]
    public void BothDirectionsIncludeTheSameCleanupRuleAndStyleHeading(TranslationDirection direction)
    {
        const string expectedRule = """4. Silently infer and correct obvious typos, homophone mistakes, or speech-to-text errors from context. Omit meaningless filler words and verbal disfluencies (e.g. "嗯", "呃", "那个", "就是说", "uh", "um"), while preserving genuine tone and emotional nuance.""";
        var messages = PromptBuilder.BuildMessages("嗯, um", new TranslationMode.Persona("书面", "formal style"), direction);
        var lines = messages[0].Content.Split('\n').Select(line => line.TrimEnd('\r')).ToArray();

        Assert.Contains("Target style:", lines);
        var styleIdx = Array.IndexOf(lines, "Target style:");
        Assert.Equal("formal style", lines[styleIdx + 1]);
        Assert.Equal(expectedRule, lines[^1]);
        Assert.DoesNotContain("persona", messages[0].Content, StringComparison.OrdinalIgnoreCase);
        Assert.Equal("嗯, um", messages[1].Content);
    }

    [Fact]
    public void PromptUsesOnlyCleanedTwentyCharacterTargetName()
    {
        var expected = "Old " + new string('文', 16);
        var target = ResolvedTargetLanguage.Resolve(TargetLanguageChoice.Custom.Instance,
            "Old\r\n\t\a" + new string('文', 16) + "EXCESS", TranslationLanguage.English);
        var prompt = PromptBuilder.BuildMessages("Hello", new TranslationMode.Colloquial(),
            TranslationDirection.ToTarget, TranslationLanguage.English, target)[0].Content;
        Assert.Contains("Target language: " + expected, prompt.ReplaceLineEndings("\n").Split('\n'));
        Assert.DoesNotContain("EXCESS", prompt);
    }

    [Theory]
    [InlineData(TranslationDirection.ToTarget)]
    [InlineData(TranslationDirection.Auto)]
    public void CustomBareChinesePlaceNameExpandsToDialectAndStripsLegacyEnglishStyle(TranslationDirection direction)
    {
        const string legacyEnglishStyle = """
            首先我的内容或许有错字,语气词.这些词汇你需要自动过滤掉.
            地道、松弛的美式/英式日常聊天口语（如 "What'd you have for dinner?"）。
            - 遇到中式热词（如 no zuo no die、niubility）自然使用。
            """;
        var fuzhou = ResolvedTargetLanguage.Resolve(
            TargetLanguageChoice.Custom.Instance,
            "江西抚州",
            TranslationLanguage.SimplifiedChinese);

        var messages = PromptBuilder.BuildMessages(
            "这次肯定老老实实飙四川话",
            new TranslationMode.Colloquial(legacyEnglishStyle),
            direction,
            TranslationLanguage.SimplifiedChinese,
            fuzhou);

        var system = messages[0].Content;
        Assert.Contains("Target language: 江西抚州", system);
        Assert.Contains("江西抚州话（江西抚州地道方言）", system);
        Assert.Contains("自动过滤掉", system);
        Assert.DoesNotContain("美式/英式", system);
        Assert.DoesNotContain("What'd you have for dinner?", system);
        Assert.DoesNotContain("no zuo no die", system, StringComparison.OrdinalIgnoreCase);
        Assert.Contains("NEVER output English", system);
        Assert.Contains("no clarifying questions", system);

        var classical = ResolvedTargetLanguage.Resolve(
            TargetLanguageChoice.Custom.Instance,
            "文言文",
            TranslationLanguage.SimplifiedChinese);
        var classicalSystem = PromptBuilder.BuildMessages(
            "明天见",
            new TranslationMode.Persona("书面", "正式、得体的书面及商务英语。"),
            direction,
            TranslationLanguage.SimplifiedChinese,
            classical)[0].Content;
        Assert.DoesNotContain("文言文话", classicalSystem);
        Assert.DoesNotContain("商务英语", classicalSystem);
        Assert.Contains("商务表达", classicalSystem);
    }

    [Fact]
    public void PresetNonEnglishTargetStripsLegacyEnglishStyleWhileCustomEnglishPreservesIt()
    {
        var japanese = ResolvedTargetLanguage.Resolve(
            new TargetLanguageChoice.Preset(TranslationLanguage.Japanese),
            "",
            TranslationLanguage.SimplifiedChinese);

        var jaSystem = PromptBuilder.BuildMessages(
            "明天见",
            new TranslationMode.Persona("书面", "正式、得体的书面及商务英语。"),
            TranslationDirection.Auto,
            TranslationLanguage.SimplifiedChinese,
            japanese)[0].Content;

        Assert.Contains("Target language: Japanese", jaSystem);
        Assert.Contains("NEVER output English", jaSystem);
        Assert.DoesNotContain("商务英语", jaSystem);
        Assert.Contains("商务表达", jaSystem);

        var customEnglish = ResolvedTargetLanguage.Resolve(
            TargetLanguageChoice.Custom.Instance,
            "美式英语",
            TranslationLanguage.SimplifiedChinese);
        var enSystem = PromptBuilder.BuildMessages(
            "明天见",
            new TranslationMode.Colloquial(),
            TranslationDirection.Auto,
            TranslationLanguage.SimplifiedChinese,
            customEnglish)[0].Content;
        Assert.DoesNotContain("NEVER output English", enSystem);
        Assert.Contains("no zuo no die", enSystem, StringComparison.OrdinalIgnoreCase);
    }
}

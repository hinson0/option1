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
}

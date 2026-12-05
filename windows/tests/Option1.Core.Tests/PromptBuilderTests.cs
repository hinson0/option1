using Option1.Core;
using Xunit;

namespace Option1.Core.Tests;

public sealed class PromptBuilderTests
{
    [Fact]
    public void BuildMessagesToEnglishIncludesStyleAndRules()
    {
        var messages = PromptBuilder.BuildMessages("你好世界", new TranslationMode.Colloquial(), TranslationDirection.ToEnglish);

        Assert.Equal(2, messages.Count);
        Assert.Equal("system", messages[0].Role);
        Assert.Contains("direct, high-accuracy English translator", messages[0].Content);
        Assert.Contains("no zuo no die", messages[0].Content);
        Assert.Equal("user", messages[1].Role);
        Assert.Equal("你好世界", messages[1].Content);
    }

    [Fact]
    public void BuildMessagesAutoDirectionSupportsBilingualChineseAndEnglish()
    {
        var mode = new TranslationMode.Persona("计算机", "Precise software engineering English.");
        var messages = PromptBuilder.BuildMessages("Rate limiter", mode, TranslationDirection.Auto);

        Assert.Equal("system", messages[0].Role);
        Assert.Contains("bilingual translator between Chinese and English", messages[0].Content);
        Assert.Contains("Simplified Chinese", messages[0].Content);
        Assert.Contains("Precise software engineering English.", messages[0].Content);
        Assert.Equal("Rate limiter", messages[1].Content);
    }
}

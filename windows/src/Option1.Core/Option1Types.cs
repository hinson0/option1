using System.Globalization;
using System.Text;

namespace Option1.Core;

public abstract record TranslationMode
{
    private TranslationMode()
    {
    }

    public sealed record Colloquial(string? CustomInstruction = null) : TranslationMode;

    public sealed record Persona(string Label, string Instruction) : TranslationMode;

    public string HudLabel => this switch
    {
        Colloquial => "口语",
        Persona p => string.IsNullOrWhiteSpace(p.Label) ? "自定义" : p.Label.Trim(),
        _ => "自定义"
    };
}

public enum TranslationPresentation
{
    Auto,
    ResultCard
}

public enum PersonaPreset
{
    Colloquial,
    Formal,
    ComputerScience,
    Medical,
    Academic
}

public static class PersonaPresetExtensions
{
    public static IReadOnlyList<PersonaPreset> AllPresets { get; } =
    [
        PersonaPreset.Colloquial,
        PersonaPreset.Formal,
        PersonaPreset.ComputerScience,
        PersonaPreset.Medical,
        PersonaPreset.Academic
    ];

    public static string RawValue(this PersonaPreset preset) => preset switch
    {
        PersonaPreset.Colloquial => "colloquial",
        PersonaPreset.Formal => "formal",
        PersonaPreset.ComputerScience => "computerScience",
        PersonaPreset.Medical => "medical",
        PersonaPreset.Academic => "academic",
        _ => "computerScience"
    };

    public static PersonaPreset? FromRawValue(string? raw) => raw switch
    {
        "colloquial" => PersonaPreset.Colloquial,
        "formal" => PersonaPreset.Formal,
        "computerScience" => PersonaPreset.ComputerScience,
        "medical" => PersonaPreset.Medical,
        "academic" => PersonaPreset.Academic,
        _ => null
    };

    public static string DisplayName(this PersonaPreset preset) => preset switch
    {
        PersonaPreset.Colloquial => "口语化",
        PersonaPreset.Formal => "书面",
        PersonaPreset.ComputerScience => "计算机",
        PersonaPreset.Medical => "医疗",
        PersonaPreset.Academic => "学术",
        _ => "计算机"
    };

    public static string DefaultInstruction(this PersonaPreset preset) => preset switch
    {
        PersonaPreset.Colloquial => """
            地道、松弛的日常聊天口语——像母语者跟朋友、伴侣、熟人发消息一样自然（不要死板教科书腔）。
            - 多用自然简短的日常表达与语气词，优先口语流畅度和人味。
            - 译为英语时，遇到已被英文词典或主流网络文化收录的中式热词/梗（如 no zuo no die、niubility、add oil、long time no see、people mountain people sea、you can you up、guanxi、tuhao），在符合语境和幽默感时直接自然使用，不要强行翻成干巴巴的书面语。
            """,
        PersonaPreset.Formal => "正式、得体的书面及商务表达。措辞清晰礼貌、结构严谨，避免俚语和过于随意的口语缩写，适合邮件、公告与正式沟通。",
        PersonaPreset.ComputerScience => "精准、简练的计算机与软件工程专业表达，使用地道的技术术语（架构、系统、算法、协议、代码评审），适合技术文档、PR、Issue 和开发沟通。",
        PersonaPreset.Medical => "准确、专业的临床与生物医学表达，使用规范的医学术语，表述客观严谨、清晰无歧义。",
        PersonaPreset.Academic => "严谨、达到论文发表水准的学术表达，措辞客观克制、逻辑清晰、术语规范，适合科研论文、摘要与学术交流。",
        _ => DefaultInstruction(PersonaPreset.ComputerScience)
    };
}

public enum TranslationLanguage
{
    English,
    Japanese,
    Korean,
    Cantonese,
    TraditionalChinese,
    French,
    German,
    Spanish,
    Russian,
    SimplifiedChinese
}

public static class TranslationLanguageExtensions
{
    public static IReadOnlyList<TranslationLanguage> AllLanguages { get; } =
    [
        TranslationLanguage.English,
        TranslationLanguage.Japanese,
        TranslationLanguage.Korean,
        TranslationLanguage.Cantonese,
        TranslationLanguage.TraditionalChinese,
        TranslationLanguage.French,
        TranslationLanguage.German,
        TranslationLanguage.Spanish,
        TranslationLanguage.Russian,
        TranslationLanguage.SimplifiedChinese
    ];

    public static string RawValue(this TranslationLanguage language) => language switch
    {
        TranslationLanguage.English => "english",
        TranslationLanguage.Japanese => "japanese",
        TranslationLanguage.Korean => "korean",
        TranslationLanguage.Cantonese => "cantonese",
        TranslationLanguage.TraditionalChinese => "traditionalChinese",
        TranslationLanguage.French => "french",
        TranslationLanguage.German => "german",
        TranslationLanguage.Spanish => "spanish",
        TranslationLanguage.Russian => "russian",
        TranslationLanguage.SimplifiedChinese => "simplifiedChinese",
        _ => "english"
    };

    public static TranslationLanguage? FromRawValue(string? raw) => raw switch
    {
        "english" => TranslationLanguage.English,
        "japanese" => TranslationLanguage.Japanese,
        "korean" => TranslationLanguage.Korean,
        "cantonese" => TranslationLanguage.Cantonese,
        "traditionalChinese" => TranslationLanguage.TraditionalChinese,
        "french" => TranslationLanguage.French,
        "german" => TranslationLanguage.German,
        "spanish" => TranslationLanguage.Spanish,
        "russian" => TranslationLanguage.Russian,
        "simplifiedChinese" => TranslationLanguage.SimplifiedChinese,
        _ => null
    };

    public static string DisplayName(this TranslationLanguage language) => language switch
    {
        TranslationLanguage.English => "英语",
        TranslationLanguage.Japanese => "日语",
        TranslationLanguage.Korean => "韩语",
        TranslationLanguage.Cantonese => "粤语",
        TranslationLanguage.TraditionalChinese => "繁体中文",
        TranslationLanguage.French => "法语",
        TranslationLanguage.German => "德语",
        TranslationLanguage.Spanish => "西班牙语",
        TranslationLanguage.Russian => "俄语",
        TranslationLanguage.SimplifiedChinese => "简体中文",
        _ => "英语"
    };

    public static string ShortLabel(this TranslationLanguage language) => language switch
    {
        TranslationLanguage.English => "EN",
        TranslationLanguage.Japanese => "日",
        TranslationLanguage.Korean => "韩",
        TranslationLanguage.Cantonese => "粤",
        TranslationLanguage.TraditionalChinese => "繁",
        TranslationLanguage.French => "FR",
        TranslationLanguage.German => "DE",
        TranslationLanguage.Spanish => "ES",
        TranslationLanguage.Russian => "RU",
        TranslationLanguage.SimplifiedChinese => "简",
        _ => "EN"
    };

    public static string PromptName(this TranslationLanguage language) => language switch
    {
        TranslationLanguage.English => "English",
        TranslationLanguage.Japanese => "Japanese",
        TranslationLanguage.Korean => "Korean",
        TranslationLanguage.Cantonese => "Cantonese (idiomatic spoken Hong Kong / Guangdong Cantonese using authentic vernacular Cantonese characters such as 唔、咗、喺、畀、咩、啲、嘢)",
        TranslationLanguage.TraditionalChinese => "Traditional Chinese",
        TranslationLanguage.French => "French",
        TranslationLanguage.German => "German",
        TranslationLanguage.Spanish => "Spanish",
        TranslationLanguage.Russian => "Russian",
        TranslationLanguage.SimplifiedChinese => "Simplified Chinese",
        _ => "English"
    };

    public static bool IsQuickDefault(this TranslationLanguage language) => language is
        TranslationLanguage.English or
        TranslationLanguage.Japanese or
        TranslationLanguage.Korean or
        TranslationLanguage.Cantonese;

    public static bool IsChineseStandard(this TranslationLanguage language) => language is
        TranslationLanguage.SimplifiedChinese or
        TranslationLanguage.TraditionalChinese;

    public static TranslationLanguage FallbackTargetAvoiding(TranslationLanguage native) =>
        native == TranslationLanguage.English
            ? TranslationLanguage.SimplifiedChinese
            : TranslationLanguage.English;
}

public abstract record TargetLanguageChoice
{
    private TargetLanguageChoice()
    {
    }

    public sealed record Preset(TranslationLanguage Value) : TargetLanguageChoice;

    public sealed record Custom : TargetLanguageChoice
    {
        public static Custom Instance { get; } = new();
    }

    public string RawValue => this switch
    {
        Preset p => p.Value.RawValue(),
        Custom => "custom",
        _ => "english"
    };

    public static TargetLanguageChoice FromRawValue(string? raw)
    {
        if (string.Equals(raw, "custom", StringComparison.Ordinal))
        {
            return Custom.Instance;
        }
        return TranslationLanguageExtensions.FromRawValue(raw) is { } lang
            ? new Preset(lang)
            : new Preset(TranslationLanguage.English);
    }
}

public sealed record ResolvedTargetLanguage(
    TargetLanguageChoice Choice,
    TranslationLanguage? Preset,
    string DisplayName,
    string ShortLabel,
    string PromptName,
    bool IsCustomFallback = false)
{
    public bool IsEnglish => Preset == TranslationLanguage.English;
    public bool IsCantonese => Preset == TranslationLanguage.Cantonese;

    public static ResolvedTargetLanguage English { get; } = new(
        new TargetLanguageChoice.Preset(TranslationLanguage.English),
        TranslationLanguage.English,
        TranslationLanguage.English.DisplayName(),
        TranslationLanguage.English.ShortLabel(),
        TranslationLanguage.English.PromptName());

    public static string SanitizeCustomName(string? name)
    {
        if (string.IsNullOrEmpty(name)) return string.Empty;
        var cleaned = new StringBuilder();
        var pendingSpace = false;
        foreach (var ch in name)
        {
            if (char.IsWhiteSpace(ch))
            {
                pendingSpace = cleaned.Length > 0;
            }
            else if (!char.IsControl(ch))
            {
                if (pendingSpace) cleaned.Append(' ');
                cleaned.Append(ch);
                pendingSpace = false;
            }
        }
        return TakeTextElements(cleaned.ToString(), 20).TrimEnd(' ');
    }

    private static string TakeTextElements(string value, int count)
    {
        if (value.Length <= count) return value;
        var end = 0;
        while (end < value.Length && count-- > 0)
        {
            end += StringInfo.GetNextTextElementLength(value.AsSpan(end));
        }
        return value[..end];
    }

    public static ResolvedTargetLanguage Resolve(
        TargetLanguageChoice choice,
        string? customName,
        TranslationLanguage nativeLanguage)
    {
        switch (choice)
        {
            case TargetLanguageChoice.Preset p:
                var effective = p.Value == nativeLanguage
                    ? TranslationLanguageExtensions.FallbackTargetAvoiding(nativeLanguage)
                    : p.Value;
                return new ResolvedTargetLanguage(
                    new TargetLanguageChoice.Preset(effective),
                    effective,
                    effective.DisplayName(),
                    effective.ShortLabel(),
                    effective.PromptName());

            case TargetLanguageChoice.Custom:
                var trimmed = SanitizeCustomName(customName);
                if (string.IsNullOrEmpty(trimmed))
                {
                    var fallback = TranslationLanguageExtensions.FallbackTargetAvoiding(nativeLanguage);
                    return new ResolvedTargetLanguage(
                        TargetLanguageChoice.Custom.Instance,
                        fallback,
                        fallback.DisplayName(),
                        fallback.ShortLabel(),
                        fallback.PromptName(),
                        IsCustomFallback: true);
                }
                return new ResolvedTargetLanguage(
                    TargetLanguageChoice.Custom.Instance,
                    null,
                    trimmed,
                    MakeCustomShortLabel(trimmed),
                    trimmed);

            default:
                return English;
        }
    }

    public static string MakeCustomShortLabel(string name)
    {
        var trimmed = SanitizeCustomName(name);
        if (string.IsNullOrEmpty(trimmed))
        {
            return "EN";
        }
        var isPureAscii = trimmed.All(c => c <= 0x7F);
        if (isPureAscii)
        {
            var alnum = new string(trimmed.Where(char.IsLetterOrDigit).ToArray());
            var source = string.IsNullOrEmpty(alnum) ? trimmed : alnum;
            return (source.Length <= 2 ? source : source[..2]).ToUpperInvariant();
        }
        return TakeTextElements(trimmed, 2);
    }
}

public enum Option1ErrorKind
{
    MissingApiKey,
    EmptyInput,
    FocusChanged,
    ElevatedTargetBlocked,
    ClipboardBusy,
    HotkeyRegistrationFailed,
    ApiError,
    NetworkFailure,
    InvalidResponse
}

public sealed class Option1Exception : Exception
{
    public Option1ErrorKind Kind { get; }
    public int? StatusCode { get; }
    public string Detail { get; }

    public Option1Exception(
        Option1ErrorKind kind,
        string detail = "",
        int? statusCode = null,
        Exception? innerException = null)
        : base(BuildHudMessage(kind, detail, statusCode), innerException)
    {
        Kind = kind;
        StatusCode = statusCode;
        Detail = detail;
    }

    public string HudMessage => BuildHudMessage(Kind, Detail, StatusCode);

    public static string BuildHudMessage(Option1ErrorKind kind, string detail = "", int? statusCode = null) =>
        kind switch
        {
            Option1ErrorKind.MissingApiKey => "请先在托盘设置中配置 API Key",
            Option1ErrorKind.EmptyInput => "未检测到可翻译文本",
            Option1ErrorKind.FocusChanged => "已切换窗口，已取消替换",
            Option1ErrorKind.ElevatedTargetBlocked => "目标窗口为管理员权限，无法自动替换",
            Option1ErrorKind.ClipboardBusy => "剪贴板正被其他程序占用，请稍后重试",
            Option1ErrorKind.HotkeyRegistrationFailed => string.IsNullOrWhiteSpace(detail)
                ? "快捷键注册失败（可能存在冲突）"
                : detail,
            Option1ErrorKind.ApiError => $"翻译接口错误 ({statusCode ?? 0})",
            Option1ErrorKind.NetworkFailure => "网络请求失败或超时",
            Option1ErrorKind.InvalidResponse => "翻译接口返回格式异常",
            _ => "翻译处理失败"
        };
}

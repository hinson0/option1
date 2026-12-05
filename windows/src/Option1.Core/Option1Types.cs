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
            地道、松弛的美式/英式日常聊天口语——像母语者跟朋友、伴侣、熟人发消息一样自然（不要死板教科书英语）。
            - 多用自然缩略和日常表达（如 "What'd you have for dinner?"、"Let's hit up..."、"gonna"、"no worries"、"sounds like a plan"）。
            - 简短顺口、有人味，优先口语流畅度。
            - 遇到已被英文词典或主流网络文化收录的中式热词/梗（如 no zuo no die、niubility、add oil、long time no see、people mountain people sea、you can you up、guanxi、tuhao），在符合语境和幽默感时直接自然使用，不要强行翻成干巴巴的书面语。
            """,
        PersonaPreset.Formal => "正式、得体的书面及商务英语。措辞清晰礼貌、结构严谨，避免俚语和过于随意的口语缩写，适合邮件、公告与正式沟通。",
        PersonaPreset.ComputerScience => "精准、简练的计算机与软件工程英文，使用地道的技术术语（架构、系统、算法、协议、代码评审），适合技术文档、PR、Issue 和开发沟通。",
        PersonaPreset.Medical => "准确、专业的临床与生物医学英文，使用规范的医学术语，表述客观严谨、清晰无歧义。",
        PersonaPreset.Academic => "严谨、达到论文发表水准的学术英文，措辞客观克制、逻辑清晰、术语规范，适合科研论文、摘要与学术交流。",
        _ => DefaultInstruction(PersonaPreset.ComputerScience)
    };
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

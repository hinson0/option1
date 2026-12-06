using System.Text;
using System.Text.Json;
using System.Text.Json.Serialization;

namespace Option1.Core;

public sealed record ApiConfig(
    [property: JsonPropertyName("apiKey")] string ApiKey,
    [property: JsonPropertyName("baseURL")] string BaseUrl,
    [property: JsonPropertyName("model")] string Model)
{
    public const string DefaultBaseUrl = "https://api.deepseek.com/v1";
    public const string DefaultModel = "deepseek-chat";

    public ApiConfig()
        : this("", DefaultBaseUrl, DefaultModel)
    {
    }

    public static ApiConfig Default { get; } = new();

    [JsonIgnore]
    public bool IsOfficialDeepSeekEndpoint
    {
        get
        {
            var trimmed = (BaseUrl ?? string.Empty).Trim();
            if (!Uri.TryCreate(trimmed, UriKind.Absolute, out var uri))
            {
                return false;
            }
            if (!string.Equals(uri.Scheme, Uri.UriSchemeHttps, StringComparison.OrdinalIgnoreCase))
            {
                return false;
            }
            var host = uri.Host.ToLowerInvariant();
            return host == "api.deepseek.com" || host == "deepseek.com" || host.EndsWith(".deepseek.com", StringComparison.Ordinal);
        }
    }

    public string ResolveApiKey(IReadOnlyDictionary<string, string>? environment = null)
    {
        var stored = (ApiKey ?? string.Empty).Trim();
        if (!string.IsNullOrEmpty(stored))
        {
            return stored;
        }
        if (!IsOfficialDeepSeekEndpoint)
        {
            return string.Empty;
        }
        if (environment is not null)
        {
            return environment.TryGetValue("DEEPSEEK_API_KEY", out var envVal)
                ? (envVal ?? string.Empty).Trim()
                : string.Empty;
        }
        return (Environment.GetEnvironmentVariable("DEEPSEEK_API_KEY") ?? string.Empty).Trim();
    }
}

[JsonConverter(typeof(ActivePersonaSelectionJsonConverter))]
public abstract record ActivePersonaSelection
{
    private ActivePersonaSelection()
    {
    }

    public sealed record Preset(PersonaPreset Value) : ActivePersonaSelection;

    public sealed record Custom : ActivePersonaSelection
    {
        public static Custom Instance { get; } = new();
    }
}

internal sealed class ActivePersonaSelectionJsonConverter : JsonConverter<ActivePersonaSelection>
{
    public override ActivePersonaSelection Read(ref Utf8JsonReader reader, Type typeToConvert, JsonSerializerOptions options)
    {
        using var doc = JsonDocument.ParseValue(ref reader);
        var root = doc.RootElement;
        if (root.ValueKind != JsonValueKind.Object)
        {
            throw new JsonException("Expected a style selection object.");
        }
        if (root.TryGetProperty("custom", out var custom))
        {
            return custom.ValueKind == JsonValueKind.Object
                ? ActivePersonaSelection.Custom.Instance
                : throw new JsonException("Expected a custom style object.");
        }
        if (!root.TryGetProperty("preset", out var preset))
        {
            return new ActivePersonaSelection.Preset(PersonaPreset.Formal);
        }
        if (preset.ValueKind != JsonValueKind.Object ||
            !preset.TryGetProperty("_0", out var raw) || raw.ValueKind != JsonValueKind.String)
        {
            throw new JsonException("Expected a preset style name.");
        }
        return new ActivePersonaSelection.Preset(PersonaPresetExtensions.FromRawValue(raw.GetString()) ?? PersonaPreset.Formal);
    }

    public override void Write(Utf8JsonWriter writer, ActivePersonaSelection value, JsonSerializerOptions options)
    {
        writer.WriteStartObject();
        switch (value)
        {
            case ActivePersonaSelection.Preset p:
                writer.WritePropertyName("preset");
                writer.WriteStartObject();
                writer.WriteString("_0", p.Value.RawValue());
                writer.WriteEndObject();
                break;
            case ActivePersonaSelection.Custom:
                writer.WritePropertyName("custom");
                writer.WriteStartObject();
                writer.WriteEndObject();
                break;
        }
        writer.WriteEndObject();
    }
}

public sealed record PersonaConfig(
    [property: JsonPropertyName("inPlaceSelection")] ActivePersonaSelection InPlaceSelection,
    [property: JsonPropertyName("popupSelection")] ActivePersonaSelection PopupSelection,
    [property: JsonPropertyName("customText")] string CustomText,
    [property: JsonPropertyName("presetPrompts")] IReadOnlyDictionary<string, string> PresetPrompts)
{
    public PersonaConfig()
        : this(new ActivePersonaSelection.Preset(PersonaPreset.Colloquial),
            new ActivePersonaSelection.Preset(PersonaPreset.Formal), "", new Dictionary<string, string>())
    {
    }

    public static PersonaConfig Default { get; } = new();

    public string PromptFor(PersonaPreset preset)
    {
        if (PresetPrompts is not null && PresetPrompts.TryGetValue(preset.RawValue(), out var prompt))
        {
            return prompt;
        }
        return preset.DefaultInstruction();
    }

    public PersonaConfig WithPrompt(string text, PersonaPreset preset)
    {
        var next = PresetPrompts is null
            ? new Dictionary<string, string>()
            : new Dictionary<string, string>(PresetPrompts);
        if (text == preset.DefaultInstruction())
        {
            next.Remove(preset.RawValue());
        }
        else
        {
            next[preset.RawValue()] = text;
        }
        return this with { PresetPrompts = next };
    }

    public PersonaConfig WithResetPrompt(PersonaPreset preset)
    {
        if (PresetPrompts is null || !PresetPrompts.ContainsKey(preset.RawValue()))
        {
            return this;
        }
        var next = new Dictionary<string, string>(PresetPrompts);
        next.Remove(preset.RawValue());
        return this with { PresetPrompts = next };
    }

    public bool IsPromptCustomized(PersonaPreset preset)
    {
        if (PresetPrompts is null || !PresetPrompts.TryGetValue(preset.RawValue(), out var overrideText))
        {
            return false;
        }
        return overrideText != preset.DefaultInstruction();
    }

    public string EditorTextFor(ActivePersonaSelection selection) => selection switch
    {
        ActivePersonaSelection.Preset p => PromptFor(p.Value),
        ActivePersonaSelection.Custom => CustomText ?? string.Empty,
        _ => string.Empty
    };

    public PersonaConfig WithEditorText(string newValue, ActivePersonaSelection selection) => selection switch
    {
        ActivePersonaSelection.Preset p => WithPrompt(newValue, p.Value),
        ActivePersonaSelection.Custom => this with { CustomText = newValue },
        _ => this
    };

    public bool CanResetPromptFor(ActivePersonaSelection selection) => selection switch
    {
        ActivePersonaSelection.Preset p => IsPromptCustomized(p.Value),
        ActivePersonaSelection.Custom => !string.IsNullOrEmpty(CustomText),
        _ => false
    };

    public PersonaConfig WithResetPromptFor(ActivePersonaSelection selection) => selection switch
    {
        ActivePersonaSelection.Preset p => WithResetPrompt(p.Value),
        ActivePersonaSelection.Custom => this with { CustomText = "" },
        _ => this
    };

    [JsonIgnore]
    public TranslationMode ResolvedColloquialMode =>
        new TranslationMode.Colloquial(PromptFor(PersonaPreset.Colloquial));

    [JsonIgnore]
    public TranslationMode ResolvedInPlaceMode => ResolveMode(InPlaceSelection);

    [JsonIgnore]
    public TranslationMode ResolvedPopupMode => ResolveMode(PopupSelection);

    public TranslationMode ResolveMode(ActivePersonaSelection selection) => selection switch
    {
        ActivePersonaSelection.Preset { Value: PersonaPreset.Colloquial } => ResolvedColloquialMode,
        ActivePersonaSelection.Preset p => new TranslationMode.Persona(p.Value.DisplayName(), PromptFor(p.Value)),
        ActivePersonaSelection.Custom => string.IsNullOrWhiteSpace(CustomText)
            ? ResolvedColloquialMode
            : new TranslationMode.Persona("自定义", CustomText.Trim()),
        _ => ResolvedColloquialMode
    };
}

[JsonConverter(typeof(TranslationDirectionJsonConverter))]
public enum TranslationDirection
{
    Auto,
    ToTarget
}

internal sealed class TranslationDirectionJsonConverter : JsonConverter<TranslationDirection>
{
    public override TranslationDirection Read(ref Utf8JsonReader reader, Type typeToConvert, JsonSerializerOptions options)
    {
        if (reader.TokenType != JsonTokenType.String)
        {
            return TranslationDirection.Auto;
        }
        return reader.GetString() switch
        {
            "auto" => TranslationDirection.Auto,
            "toTarget" or "toEnglish" => TranslationDirection.ToTarget,
            _ => TranslationDirection.Auto
        };
    }

    public override void Write(Utf8JsonWriter writer, TranslationDirection value, JsonSerializerOptions options)
    {
        writer.WriteStringValue(value == TranslationDirection.ToTarget ? "toTarget" : "auto");
    }
}

internal sealed class TranslationLanguageJsonConverter : JsonConverter<TranslationLanguage>
{
    public override TranslationLanguage Read(ref Utf8JsonReader reader, Type typeToConvert, JsonSerializerOptions options)
    {
        if (reader.TokenType != JsonTokenType.String)
        {
            return TranslationLanguage.SimplifiedChinese;
        }
        return TranslationLanguageExtensions.FromRawValue(reader.GetString()) ?? TranslationLanguage.SimplifiedChinese;
    }

    public override void Write(Utf8JsonWriter writer, TranslationLanguage value, JsonSerializerOptions options)
    {
        writer.WriteStringValue(value.RawValue());
    }
}

internal sealed class TargetLanguageChoiceJsonConverter : JsonConverter<TargetLanguageChoice>
{
    public override TargetLanguageChoice Read(ref Utf8JsonReader reader, Type typeToConvert, JsonSerializerOptions options)
    {
        if (reader.TokenType != JsonTokenType.String)
        {
            return new TargetLanguageChoice.Preset(TranslationLanguage.English);
        }
        return TargetLanguageChoice.FromRawValue(reader.GetString());
    }

    public override void Write(Utf8JsonWriter writer, TargetLanguageChoice value, JsonSerializerOptions options)
    {
        writer.WriteStringValue(value.RawValue);
    }
}

public static class TranslationDirectionExtensions
{
    public static string DisplayName(this TranslationDirection direction) => direction switch
    {
        TranslationDirection.Auto => "双向自动互译",
        TranslationDirection.ToTarget => "固定译为目标语言",
        _ => "双向自动互译"
    };
}

public sealed record TranslationBehaviorConfig(
    [property: JsonPropertyName("direction")] TranslationDirection Direction,
    [property: JsonPropertyName("showCardOnReadOnly")] bool ShowCardOnReadOnly,
    [property: JsonPropertyName("nativeLanguage"), JsonConverter(typeof(TranslationLanguageJsonConverter))] TranslationLanguage NativeLanguage = TranslationLanguage.SimplifiedChinese,
    [property: JsonPropertyName("targetLanguage"), JsonConverter(typeof(TargetLanguageChoiceJsonConverter))] TargetLanguageChoice? TargetLanguage = null,
    [property: JsonPropertyName("customTargetLanguage")] string CustomTargetLanguage = "")
{
    public TargetLanguageChoice EffectiveTargetChoice =>
        TargetLanguage ?? new TargetLanguageChoice.Preset(TranslationLanguage.English);

    public TranslationBehaviorConfig()
        : this(
            TranslationDirection.Auto,
            true,
            TranslationLanguage.SimplifiedChinese,
            new TargetLanguageChoice.Preset(TranslationLanguage.English),
            "")
    {
    }

    public static TranslationBehaviorConfig Default { get; } = new();

    [JsonIgnore]
    public ResolvedTargetLanguage ResolvedTargetLanguage =>
        ResolvedTargetLanguage.Resolve(EffectiveTargetChoice, CustomTargetLanguage, NativeLanguage);

    public ResolvedTargetLanguage ResolveTargetLanguage(TargetLanguageChoice overrideChoice) =>
        ResolvedTargetLanguage.Resolve(overrideChoice, CustomTargetLanguage, NativeLanguage);

    [JsonIgnore]
    public IReadOnlyList<TranslationLanguage> AvailableTargetLanguages =>
        TranslationLanguageExtensions.AllLanguages.Where(l => l != NativeLanguage).ToList();

    [JsonIgnore]
    public IReadOnlyList<TranslationLanguage> QuickTargetLanguages =>
        AvailableTargetLanguages.Where(l => l.IsQuickDefault()).ToList();

    [JsonIgnore]
    public IReadOnlyList<TranslationLanguage> MoreTargetLanguages =>
        AvailableTargetLanguages.Where(l => !l.IsQuickDefault()).ToList();

    [JsonIgnore]
    public bool HasNonEmptyCustomTargetLanguage =>
        ResolvedTargetLanguage.SanitizeCustomName(CustomTargetLanguage).Length > 0;

    public TranslationBehaviorConfig WithNativeLanguage(TranslationLanguage newNative)
    {
        var previousNative = NativeLanguage;
        var nextTarget = EffectiveTargetChoice;
        if (nextTarget is TargetLanguageChoice.Preset p && p.Value == newNative)
        {
            nextTarget = new TargetLanguageChoice.Preset(
                previousNative == newNative
                    ? TranslationLanguageExtensions.FallbackTargetAvoiding(newNative)
                    : previousNative);
        }
        return this with
        {
            NativeLanguage = newNative,
            TargetLanguage = nextTarget
        };
    }
}

[JsonConverter(typeof(JsonStringEnumConverter<AppAppearance>))]
public enum AppAppearance
{
    [JsonStringEnumMemberName("dark")]
    Dark,
    [JsonStringEnumMemberName("light")]
    Light,
    [JsonStringEnumMemberName("system")]
    System
}

public static class AppAppearanceExtensions
{
    public static string DisplayName(this AppAppearance appearance) => appearance switch
    {
        AppAppearance.Dark => "深色",
        AppAppearance.Light => "浅色",
        AppAppearance.System => "跟随系统",
        _ => "深色"
    };
}

[JsonConverter(typeof(JsonStringEnumConverter<TrayClickAction>))]
public enum TrayClickAction
{
    [JsonStringEnumMemberName("openMainWindow")]
    OpenMainWindow,
    [JsonStringEnumMemberName("showQuickMenu")]
    ShowQuickMenu
}

public static class TrayClickActionExtensions
{
    public static string DisplayName(this TrayClickAction action) => action switch
    {
        TrayClickAction.OpenMainWindow => "打开主窗口",
        TrayClickAction.ShowQuickMenu => "轻量快捷菜单",
        _ => "打开主窗口"
    };
}

[JsonConverter(typeof(JsonStringEnumConverter<HudPosition>))]
public enum HudPosition
{
    [JsonStringEnumMemberName("bottomCenter")]
    BottomCenter,
    [JsonStringEnumMemberName("nearCursor")]
    NearCursor
}

public static class HudPositionExtensions
{
    public static string DisplayName(this HudPosition position) => position switch
    {
        HudPosition.BottomCenter => "屏幕底部居中",
        HudPosition.NearCursor => "跟随当前光标",
        _ => "屏幕底部居中"
    };
}

public sealed record UiConfig(
    [property: JsonPropertyName("appearance")] AppAppearance Appearance,
    [property: JsonPropertyName("menuBarClickAction")] TrayClickAction TrayClickAction,
    [property: JsonPropertyName("hudPosition")] HudPosition HudPosition,
    [property: JsonPropertyName("showMenuBarLanguageBadge")] bool ShowMenuBarLanguageBadge = true)
{
    public UiConfig()
        : this(AppAppearance.Dark, TrayClickAction.OpenMainWindow, HudPosition.BottomCenter, true)
    {
    }

    public static UiConfig Default { get; } = new();
}

public sealed record UpdateConfig(
    [property: JsonPropertyName("autoCheckEnabled")] bool AutoCheckEnabled,
    [property: JsonPropertyName("lastCheckDate")] DateTimeOffset? LastCheckUtc,
    [property: JsonPropertyName("lastAttemptDate")] DateTimeOffset? LastAttemptUtc = null)
{
    public UpdateConfig()
        : this(true, null, null)
    {
    }

    public static UpdateConfig Default { get; } = new();
}

public sealed record AppConfig(
    [property: JsonPropertyName("api")] ApiConfig Api,
    [property: JsonPropertyName("persona")] PersonaConfig Persona,
    [property: JsonPropertyName("hotkeys")] HotkeyConfig Hotkeys,
    [property: JsonPropertyName("translation")] TranslationBehaviorConfig Translation,
    [property: JsonPropertyName("ui")] UiConfig Ui,
    [property: JsonPropertyName("update")] UpdateConfig Update)
{
    public AppConfig()
        : this(
            ApiConfig.Default,
            PersonaConfig.Default,
            HotkeyConfig.Default,
            TranslationBehaviorConfig.Default,
            UiConfig.Default,
            UpdateConfig.Default)
    {
    }

    public static AppConfig Default { get; } = new();
}

public sealed class ConfigStore
{
    private static readonly JsonSerializerOptions JsonOptions = new()
    {
        WriteIndented = true,
        PropertyNameCaseInsensitive = true
    };

    public string FilePath { get; }

    public ConfigStore(string? filePath = null)
    {
        FilePath = string.IsNullOrWhiteSpace(filePath) ? DefaultFilePath() : filePath;
    }

    public static string DefaultFilePath()
    {
        var appData = Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData);
        if (string.IsNullOrWhiteSpace(appData))
        {
            appData = Environment.GetFolderPath(Environment.SpecialFolder.UserProfile);
        }
        return Path.Combine(appData, "option1", "config.json");
    }

    public AppConfig Load()
    {
        if (!File.Exists(FilePath))
        {
            return AppConfig.Default;
        }

        try
        {
            var raw = File.ReadAllText(FilePath, Encoding.UTF8);
            using var doc = JsonDocument.Parse(raw);
            if (doc.RootElement.ValueKind != JsonValueKind.Object)
            {
                return AppConfig.Default;
            }
            return DecodeResilient(doc.RootElement);
        }
        catch
        {
            return AppConfig.Default;
        }
    }

    public void Save(AppConfig config)
    {
        var dir = Path.GetDirectoryName(FilePath);
        if (!string.IsNullOrWhiteSpace(dir))
        {
            Directory.CreateDirectory(dir);
        }

        var json = JsonSerializer.Serialize(config, JsonOptions);
        var tempPath = $"{FilePath}.{Guid.NewGuid():N}.tmp";
        File.WriteAllText(tempPath, json, new UTF8Encoding(encoderShouldEmitUTF8Identifier: false));
        File.Move(tempPath, FilePath, overwrite: true);
    }

    private static AppConfig DecodeResilient(JsonElement root)
    {
        var api = TryDeserialize(root, "api", ApiConfig.Default);
        api = new ApiConfig(
            api.ApiKey ?? "",
            string.IsNullOrWhiteSpace(api.BaseUrl) ? ApiConfig.DefaultBaseUrl : api.BaseUrl,
            string.IsNullOrWhiteSpace(api.Model) ? ApiConfig.DefaultModel : api.Model);

        var rawPersona = TryDeserialize(root, "persona", new RawPersonaConfig());
        var hasSlotSelections = rawPersona.InPlaceSelection.ValueKind != JsonValueKind.Undefined ||
            rawPersona.PopupSelection.ValueKind != JsonValueKind.Undefined;
        var persona = new PersonaConfig(
            TryDeserialize(rawPersona.InPlaceSelection, PersonaConfig.Default.InPlaceSelection),
            TryDeserialize(hasSlotSelections ? rawPersona.PopupSelection : rawPersona.Selection, PersonaConfig.Default.PopupSelection),
            rawPersona.CustomText.ValueKind == JsonValueKind.String ? rawPersona.CustomText.GetString()! : "",
            TryDeserialize(rawPersona.PresetPrompts, PersonaConfig.Default.PresetPrompts));

        var rawHotkeys = TryDeserialize(root, "hotkeys", new RawHotkeyConfig());
        var hasInPlace = rawHotkeys.InPlace.ValueKind != JsonValueKind.Undefined;
        var hotkeys = new HotkeyConfig(
            DecodeHotkey(hasInPlace ? rawHotkeys.InPlace : rawHotkeys.Colloquial, HotkeyBinding.DefaultInPlace),
            DecodeHotkey(hasInPlace ? rawHotkeys.Popup : rawHotkeys.Persona, HotkeyBinding.DefaultPopup));

        var rawTranslation = TryDeserialize(root, "translation", new RawTranslationConfig());
        var nativeLanguage = rawTranslation.NativeLanguage.ValueKind == JsonValueKind.String
            ? TranslationLanguageExtensions.FromRawValue(rawTranslation.NativeLanguage.GetString()) ?? TranslationLanguage.SimplifiedChinese
            : TranslationLanguage.SimplifiedChinese;
        var targetLanguage = TargetLanguageChoice.FromRawValue(rawTranslation.TargetLanguage.ValueKind == JsonValueKind.String
            ? rawTranslation.TargetLanguage.GetString()
            : null);
        if (targetLanguage is TargetLanguageChoice.Preset preset && preset.Value == nativeLanguage)
        {
            targetLanguage = new TargetLanguageChoice.Preset(TranslationLanguageExtensions.FallbackTargetAvoiding(nativeLanguage));
        }
        var translation = new TranslationBehaviorConfig(
            DecodeDirection(rawTranslation.Direction),
            rawTranslation.ShowCardOnReadOnly.ValueKind is JsonValueKind.True or JsonValueKind.False
                ? rawTranslation.ShowCardOnReadOnly.GetBoolean()
                : TranslationBehaviorConfig.Default.ShowCardOnReadOnly,
            nativeLanguage,
            targetLanguage,
            ResolvedTargetLanguage.SanitizeCustomName(rawTranslation.CustomTargetLanguage.ValueKind == JsonValueKind.String
                ? rawTranslation.CustomTargetLanguage.GetString()
                : null));

        var ui = TryDeserialize(root, "ui", UiConfig.Default);
        if (!Enum.IsDefined(ui.TrayClickAction))
        {
            ui = ui with { TrayClickAction = UiConfig.Default.TrayClickAction };
        }

        var update = TryDeserialize(root, "update", UpdateConfig.Default);

        return new AppConfig(api, persona, hotkeys, translation, ui, update);
    }

    private sealed record RawPersonaConfig(
        JsonElement InPlaceSelection = default,
        JsonElement PopupSelection = default,
        JsonElement Selection = default,
        JsonElement CustomText = default,
        JsonElement PresetPrompts = default);

    private sealed record RawHotkeyConfig(
        JsonElement InPlace = default,
        JsonElement Colloquial = default,
        JsonElement Persona = default,
        JsonElement Popup = default);

    private sealed record RawTranslationConfig(
        JsonElement Direction = default,
        JsonElement ShowCardOnReadOnly = default,
        JsonElement NativeLanguage = default,
        JsonElement TargetLanguage = default,
        JsonElement CustomTargetLanguage = default);

    private static TranslationDirection DecodeDirection(JsonElement element)
    {
        if (element.ValueKind != JsonValueKind.String)
        {
            return TranslationDirection.Auto;
        }
        return element.GetString() switch
        {
            "toTarget" or "toEnglish" => TranslationDirection.ToTarget,
            _ => TranslationDirection.Auto
        };
    }

    private static HotkeyBinding DecodeHotkey(JsonElement rawBinding, HotkeyBinding fallback) =>
        TryDeserialize<HotkeyBinding?>(rawBinding, null) is { } binding && binding.Validate() is null
            ? binding
            : fallback;

    private static T TryDeserialize<T>(JsonElement root, string propertyName, T fallback) =>
        root.TryGetProperty(propertyName, out var prop) ? TryDeserialize(prop, fallback) : fallback;

    private static T TryDeserialize<T>(JsonElement prop, T fallback)
    {
        if (prop.ValueKind != JsonValueKind.Object)
        {
            return fallback;
        }
        try
        {
            return prop.Deserialize<T>(JsonOptions) ?? fallback;
        }
        catch
        {
            return fallback;
        }
    }
}

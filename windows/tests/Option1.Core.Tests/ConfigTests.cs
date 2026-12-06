using System.Text.Json;
using Option1.Core;
using Xunit;

namespace Option1.Core.Tests;

public sealed class ConfigTests : IDisposable
{
    private readonly string _tempDir;

    public ConfigTests()
    {
        _tempDir = Path.Combine(Path.GetTempPath(), $"option1-config-tests-{Guid.NewGuid():N}");
        Directory.CreateDirectory(_tempDir);
    }

    public void Dispose()
    {
        if (Directory.Exists(_tempDir))
        {
            Directory.Delete(_tempDir, recursive: true);
        }
    }

    [Fact]
    public void DefaultsMatchMacOSContractAndWindowsHotkeys()
    {
        var cfg = AppConfig.Default;

        Assert.Equal("https://api.deepseek.com/v1", cfg.Api.BaseUrl);
        Assert.Equal("deepseek-chat", cfg.Api.Model);
        Assert.Equal("", cfg.Api.ApiKey);
        Assert.Equal(new ActivePersonaSelection.Preset(PersonaPreset.Colloquial), cfg.Persona.InPlaceSelection);
        Assert.Equal(new ActivePersonaSelection.Preset(PersonaPreset.Formal), cfg.Persona.PopupSelection);
        Assert.Equal(0x31u, cfg.Hotkeys.InPlace.VirtualKeyCode);
        Assert.Equal(HotkeyModifiers.Control, cfg.Hotkeys.InPlace.Modifiers);
        Assert.Equal(0x32u, cfg.Hotkeys.Popup.VirtualKeyCode);
        Assert.Equal(HotkeyModifiers.Control, cfg.Hotkeys.Popup.Modifiers);
        Assert.Equal(TranslationDirection.Auto, cfg.Translation.Direction);
        Assert.True(cfg.Translation.ShowCardOnReadOnly);
        Assert.Equal(TranslationLanguage.SimplifiedChinese, cfg.Translation.NativeLanguage);
        Assert.Equal(new TargetLanguageChoice.Preset(TranslationLanguage.English), cfg.Translation.EffectiveTargetChoice);
        Assert.Equal("", cfg.Translation.CustomTargetLanguage);
        Assert.Equal(AppAppearance.Dark, cfg.Ui.Appearance);
        Assert.Equal(TrayClickAction.OpenMainWindow, cfg.Ui.TrayClickAction);
        Assert.Equal(HudPosition.BottomCenter, cfg.Ui.HudPosition);
        Assert.True(cfg.Ui.ShowMenuBarLanguageBadge);
        Assert.True(cfg.Update.AutoCheckEnabled);
        Assert.Null(cfg.Update.LastCheckUtc);
        Assert.Null(cfg.Update.LastAttemptUtc);
    }

    [Fact]
    public void ResolveApiKeyUsesStoredFirstAndEnvOnlyForOfficialDeepSeek()
    {
        var env = new Dictionary<string, string> { ["DEEPSEEK_API_KEY"] = "env-secret" };

        var stored = new ApiConfig("  stored-key  ", ApiConfig.DefaultBaseUrl, ApiConfig.DefaultModel);
        Assert.Equal("stored-key", stored.ResolveApiKey(env));

        var official = new ApiConfig("", "https://api.deepseek.com/v1", ApiConfig.DefaultModel);
        Assert.Equal("env-secret", official.ResolveApiKey(env));

        var thirdParty = new ApiConfig("", "https://api.openai.com/v1", "gpt-4o-mini");
        Assert.Equal("", thirdParty.ResolveApiKey(env));

        var insecureOfficial = new ApiConfig("", "http://api.deepseek.com/v1", ApiConfig.DefaultModel);
        Assert.Equal("", insecureOfficial.ResolveApiKey(env));
    }

    [Fact]
    public void SaveAndLoadRoundTripsConfigAndSurvivesCorruptOrPartialJson()
    {
        var path = Path.Combine(_tempDir, "option1", "config.json");
        var store = new ConfigStore(path);

        var missing = store.Load();
        Assert.Equal(AppConfig.Default, missing);

        var checkedAt = DateTimeOffset.Parse("2026-12-01T00:00:00Z");
        var attemptedAt = checkedAt.AddHours(5);
        var custom = AppConfig.Default with
        {
            Api = new ApiConfig("sk-test", "https://example.com/v1", "custom-model"),
            Persona = PersonaConfig.Default with
            {
                InPlaceSelection = ActivePersonaSelection.Custom.Instance,
                PopupSelection = new ActivePersonaSelection.Preset(PersonaPreset.Academic),
                CustomText = "Translate like a release note"
            },
            Hotkeys = new HotkeyConfig(new HotkeyBinding(0x41, HotkeyModifiers.Alt), new HotkeyBinding(0x42, HotkeyModifiers.Shift)),
            Translation = new TranslationBehaviorConfig(
                TranslationDirection.ToTarget,
                false,
                TranslationLanguage.SimplifiedChinese,
                new TargetLanguageChoice.Preset(TranslationLanguage.Cantonese),
                "四川话"),
            Ui = new UiConfig(AppAppearance.Light, TrayClickAction.OpenMainWindow, HudPosition.NearCursor, false),
            Update = new UpdateConfig(false, checkedAt, attemptedAt)
        };

        store.Save(custom);
        var loaded = store.Load();
        Assert.Equal(custom.Api, loaded.Api);
        Assert.Equal(custom.Persona.InPlaceSelection, loaded.Persona.InPlaceSelection);
        Assert.Equal(custom.Persona.PopupSelection, loaded.Persona.PopupSelection);
        Assert.Equal(custom.Hotkeys, loaded.Hotkeys);
        Assert.Equal("Translate like a release note", loaded.Persona.CustomText);
        Assert.Equal(custom.Translation, loaded.Translation);
        Assert.Equal(custom.Ui, loaded.Ui);
        Assert.Equal(custom.Update, loaded.Update);
        Assert.Equal(attemptedAt, loaded.Update.LastAttemptUtc);

        // Corrupt JSON safely returns Default
        File.WriteAllText(path, "{not valid json");
        Assert.Equal(AppConfig.Default, store.Load());
    }

    [Fact]
    public void LoadPreservesLastSuccessfulCheckFromLegacyUpdateConfig()
    {
        var path = Path.Combine(_tempDir, "config.json");
        File.WriteAllText(path, """
            { "update": { "autoCheckEnabled": false, "lastCheckDate": "2026-12-01T00:00:00Z" } }
            """);

        var update = new ConfigStore(path).Load().Update;

        Assert.Equal(new UpdateConfig(false, DateTimeOffset.Parse("2026-12-01T00:00:00Z")), update);
        Assert.Null(update.LastAttemptUtc);
    }

    [Theory]
    [InlineData("""{ "ui": { "appearance": "light" } }""", TrayClickAction.OpenMainWindow)]
    [InlineData("""{ "ui": { "menuBarClickAction": "showQuickMenu" } }""", TrayClickAction.ShowQuickMenu)]
    [InlineData("""{ "ui": { "menuBarClickAction": "unknown" } }""", TrayClickAction.OpenMainWindow)]
    [InlineData("""{ "ui": { "menuBarClickAction": 99 } }""", TrayClickAction.OpenMainWindow)]
    public void LoadUsesDefaultTrayClickActionUnlessConfigured(string json, TrayClickAction expected)
    {
        var path = Path.Combine(_tempDir, "config.json");
        File.WriteAllText(path, json);

        Assert.Equal(expected, new ConfigStore(path).Load().Ui.TrayClickAction);
    }

    private AppConfig LoadJson(string json)
    {
        var path = Path.Combine(_tempDir, "config.json");
        File.WriteAllText(path, json);
        return new ConfigStore(path).Load();
    }

    [Theory]
    [InlineData("""{ "colloquial": { "virtualKeyCode": 49, "modifiers": 2 }, "persona": { "virtualKeyCode": 50, "modifiers": 2 }, "popup": { "virtualKeyCode": 51, "modifiers": 2 } }""", "Ctrl+1", "Ctrl+2")]
    [InlineData("""{ "colloquial": { "virtualKeyCode": 65, "modifiers": 1 }, "persona": { "virtualKeyCode": 66, "modifiers": 4 }, "popup": { "virtualKeyCode": 67, "modifiers": 8 } }""", "Alt+A", "Shift+B")]
    [InlineData("""{ "colloquial": { "virtualKeyCode": 65, "modifiers": 1 }, "persona": { "virtualKeyCode": 66, "modifiers": 4 } }""", "Alt+A", "Shift+B")]
    [InlineData("""{ "colloquial": { "virtualKeyCode": 65, "modifiers": 1 }, "persona": { "virtualKeyCode": 17, "modifiers": 2 }, "popup": { "virtualKeyCode": 51, "modifiers": 2 } }""", "Alt+A", "Ctrl+2")]
    [InlineData("""{ "colloquial": null, "persona": { "virtualKeyCode": 66, "modifiers": 4 } }""", "Ctrl+1", "Shift+B")]
    [InlineData("""{ "popup": { "virtualKeyCode": 51, "modifiers": 2 } }""", "Ctrl+1", "Ctrl+2")]
    public void LegacyHotkeysMigrateOnlyTheFirstTwoBindings(string bindings, string inPlace, string popup)
    {
        var hotkeys = LoadJson($$"""{ "hotkeys": {{bindings}} }""").Hotkeys;

        Assert.Equal(inPlace, hotkeys.InPlace.CompactDisplayString);
        Assert.Equal(popup, hotkeys.Popup.CompactDisplayString);
    }

    [Theory]
    [InlineData("""{ "INPLACE": null, "colloquial": { "virtualKeyCode": 65, "modifiers": 1 }, "POPUP": { "virtualKeyCode": 66, "modifiers": 4 } }""", "Ctrl+1", "Shift+B")]
    [InlineData("""{ "inPlace": { "virtualKeyCode": 65, "modifiers": 1 }, "popup": { "virtualKeyCode": "bad", "modifiers": 2 } }""", "Alt+A", "Ctrl+2")]
    [InlineData("""{ "inPlace": { "virtualKeyCode": 65, "modifiers": 1 }, "persona": { "virtualKeyCode": 66, "modifiers": 4 } }""", "Alt+A", "Ctrl+2")]
    public void NewHotkeysIgnoreLegacyBindingsAndDefaultEachSlotIndependently(string bindings, string inPlace, string popup)
    {
        var hotkeys = LoadJson($$"""{ "hotkeys": {{bindings}} }""").Hotkeys;

        Assert.Equal(inPlace, hotkeys.InPlace.CompactDisplayString);
        Assert.Equal(popup, hotkeys.Popup.CompactDisplayString);
    }

    [Fact]
    public void LegacyCustomStyleAndPresetOverridesSurviveMigrationAndSave()
    {
        var config = LoadJson("""
            { "persona": {
                "selection": { "custom": {} },
                "customText": "  My style  ",
                "presetPrompts": { "academic": "My academic style", "future": "Keep this too" }
            } }
            """);
        var store = new ConfigStore(Path.Combine(_tempDir, "config.json"));
        store.Save(config);
        using var saved = JsonDocument.Parse(File.ReadAllText(store.FilePath));
        var fields = saved.RootElement.GetProperty("persona").EnumerateObject().Select(p => p.Name).Order();
        Assert.Equal(["customText", "inPlaceSelection", "popupSelection", "presetPrompts"], fields);

        var persona = store.Load().Persona;
        Assert.Equal(new ActivePersonaSelection.Preset(PersonaPreset.Colloquial), persona.InPlaceSelection);
        Assert.Equal(ActivePersonaSelection.Custom.Instance, persona.PopupSelection);
        Assert.Equal("  My style  ", persona.CustomText);
        Assert.Equal("My academic style", persona.PresetPrompts["academic"]);
        Assert.Equal("Keep this too", persona.PresetPrompts["future"]);
    }

    [Theory]
    [InlineData("""{ "selection": { "preset": { "_0": "medical" } } }""", PersonaPreset.Colloquial, PersonaPreset.Medical)]
    [InlineData("""{ "selection": { "preset": { "_0": "removed" } } }""", PersonaPreset.Colloquial, PersonaPreset.Formal)]
    [InlineData("""{ "selection": { "preset": { "_0": 7 } } }""", PersonaPreset.Colloquial, PersonaPreset.Formal)]
    [InlineData("""{ "selection": { "custom": {} }, "INPLACESELECTION": { "preset": { "_0": "medical" } } }""", PersonaPreset.Medical, PersonaPreset.Formal)]
    [InlineData("""{ "selection": { "custom": {} }, "POPUPSELECTION": { "preset": { "_0": "academic" } } }""", PersonaPreset.Colloquial, PersonaPreset.Academic)]
    [InlineData("""{ "inPlaceSelection": { "preset": { "_0": 7 } }, "popupSelection": { "preset": { "_0": "medical" } } }""", PersonaPreset.Colloquial, PersonaPreset.Medical)]
    [InlineData("""{ "selection": { "custom": {} }, "popupSelection": null }""", PersonaPreset.Colloquial, PersonaPreset.Formal)]
    [InlineData("""{ "inPlaceSelection": { "preset": { "_0": "removed" } }, "popupSelection": { "custom": false } }""", PersonaPreset.Formal, PersonaPreset.Formal)]
    public void StyleSelectionsMigrateAndRecoverIndependently(string styles, PersonaPreset inPlace, PersonaPreset popup)
    {
        var persona = LoadJson($$"""{ "persona": {{styles}} }""").Persona;

        Assert.Equal(new ActivePersonaSelection.Preset(inPlace), persona.InPlaceSelection);
        Assert.Equal(new ActivePersonaSelection.Preset(popup), persona.PopupSelection);
    }

    [Fact]
    public void EditingAndResettingOneStylePreservesTheOtherStyleAndBothBindings()
    {
        var custom = ActivePersonaSelection.Custom.Instance;
        var formal = new ActivePersonaSelection.Preset(PersonaPreset.Formal);
        var original = PersonaConfig.Default with { InPlaceSelection = formal, PopupSelection = custom };
        var edited = original.WithEditorText("Formal override", formal).WithEditorText("  Custom override  ", custom);

        Assert.False(original.CanResetPromptFor(formal));
        Assert.True(edited.CanResetPromptFor(formal));
        Assert.True(edited.CanResetPromptFor(custom));
        Assert.Equal("Formal override", edited.EditorTextFor(formal));
        Assert.Equal("  Custom override  ", edited.EditorTextFor(custom));
        Assert.Equal(new TranslationMode.Persona("书面", "Formal override"), edited.ResolvedInPlaceMode);
        Assert.Equal(new TranslationMode.Persona("自定义", "Custom override"), edited.ResolvedPopupMode);

        var reset = edited.WithResetPromptFor(formal);
        Assert.False(reset.CanResetPromptFor(formal));
        Assert.Equal(PersonaPreset.Formal.DefaultInstruction(), reset.EditorTextFor(formal));
        Assert.Equal(edited.ResolvedPopupMode, reset.ResolvedPopupMode);
        reset = reset.WithResetPromptFor(custom);
        Assert.False(reset.CanResetPromptFor(custom));
        Assert.Equal(reset.ResolvedColloquialMode, reset.ResolvedPopupMode);
        Assert.Equal(formal, reset.InPlaceSelection);
        Assert.Equal(custom, reset.PopupSelection);
        Assert.Equal(reset.ResolvedColloquialMode, reset.WithEditorText("   ", custom).ResolvedPopupMode);
    }

    [Fact]
    public void LegacyToEnglishDirectionMigratesAndNativeLanguageSwapsOnConflict()
    {
        var loaded = LoadJson("""
            { "translation": { "direction": "toEnglish", "showCardOnReadOnly": false } }
            """).Translation;

        Assert.Equal(TranslationDirection.ToTarget, loaded.Direction);
        Assert.False(loaded.ShowCardOnReadOnly);
        Assert.Equal(TranslationLanguage.SimplifiedChinese, loaded.NativeLanguage);
        Assert.Equal(new TargetLanguageChoice.Preset(TranslationLanguage.English), loaded.EffectiveTargetChoice);

        var cantonese = loaded with { TargetLanguage = new TargetLanguageChoice.Preset(TranslationLanguage.Cantonese) };
        var swapped = cantonese.WithNativeLanguage(TranslationLanguage.Cantonese);
        Assert.Equal(TranslationLanguage.Cantonese, swapped.NativeLanguage);
        Assert.Equal(new TargetLanguageChoice.Preset(TranslationLanguage.SimplifiedChinese), swapped.EffectiveTargetChoice);

        var emptyCustom = loaded with { TargetLanguage = TargetLanguageChoice.Custom.Instance, CustomTargetLanguage = "   " };
        Assert.True(emptyCustom.ResolvedTargetLanguage.IsCustomFallback);
        Assert.Equal(TranslationLanguage.English, emptyCustom.ResolvedTargetLanguage.Preset);
    }

    [Theory]
    [InlineData("""{"nativeLanguage":"english"}""", TranslationLanguage.English, TranslationLanguage.SimplifiedChinese)]
    [InlineData("""{"nativeLanguage":"english","targetLanguage":"english"}""", TranslationLanguage.English, TranslationLanguage.SimplifiedChinese)]
    [InlineData("""{"nativeLanguage":"german","targetLanguage":"german"}""", TranslationLanguage.German, TranslationLanguage.English)]
    public void DecodedTargetAvoidsNativeLanguage(string json, TranslationLanguage native, TranslationLanguage target)
    {
        var config = LoadJson("""{"translation":""" + json + "}").Translation;
        Assert.Equal(new TargetLanguageChoice.Preset(target), config.TargetLanguage);
        Assert.Equal(native, config.NativeLanguage);
        var available = TranslationLanguageExtensions.AllLanguages.Where(l => l != native);
        Assert.Equal(available.Where(l => l.IsQuickDefault()), config.QuickTargetLanguages);
        Assert.Equal(available.Where(l => !l.IsQuickDefault()), config.MoreTargetLanguages);
    }

    [Fact]
    public void CustomNameCleansControlsAndLimitsWholeCharacters()
    {
        var target = ResolvedTargetLanguage.Resolve(TargetLanguageChoice.Custom.Instance,
            " \tA\0\r\n  B" + new string('语', 16) + "👩‍💻X", TranslationLanguage.English);
        Assert.Equal("A B" + new string('语', 16) + "👩‍💻", target.DisplayName);
        Assert.Equal(target.DisplayName, target.PromptName);
        var blank = ResolvedTargetLanguage.Resolve(TargetLanguageChoice.Custom.Instance, "\a\n", TranslationLanguage.English);
        Assert.True(blank.IsCustomFallback);
        Assert.Equal(TranslationLanguage.SimplifiedChinese, blank.Preset);
    }

    [Theory]
    [InlineData(" ", "EN")]
    [InlineData("?!", "?!")]
    [InlineData("-t1", "T1")]
    [InlineData("四川话", "四川")]
    [InlineData("文👩‍💻语", "文👩‍💻")]
    public void CustomShortLabelUsesTwoWholeCharacters(string name, string expected)
    {
        Assert.Equal(expected, ResolvedTargetLanguage.MakeCustomShortLabel(name));
    }
}

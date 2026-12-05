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
        Assert.Equal(new ActivePersonaSelection.Preset(PersonaPreset.ComputerScience), cfg.Persona.Selection);
        Assert.Equal(0x31u, cfg.Hotkeys.Colloquial.VirtualKeyCode);
        Assert.Equal(HotkeyModifiers.Control, cfg.Hotkeys.Colloquial.Modifiers);
        Assert.Equal(0x32u, cfg.Hotkeys.Persona.VirtualKeyCode);
        Assert.Equal(HotkeyModifiers.Control, cfg.Hotkeys.Persona.Modifiers);
        Assert.Equal(TranslationDirection.Auto, cfg.Translation.Direction);
        Assert.True(cfg.Translation.ShowCardOnReadOnly);
        Assert.Equal(AppAppearance.Dark, cfg.Ui.Appearance);
        Assert.Equal(TrayClickAction.OpenMainWindow, cfg.Ui.TrayClickAction);
        Assert.Equal(HudPosition.BottomCenter, cfg.Ui.HudPosition);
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
                Selection = ActivePersonaSelection.Custom.Instance,
                CustomText = "Translate like a release note"
            },
            Translation = new TranslationBehaviorConfig(TranslationDirection.ToEnglish, false),
            Ui = new UiConfig(AppAppearance.Light, TrayClickAction.OpenMainWindow, HudPosition.NearCursor),
            Update = new UpdateConfig(false, checkedAt, attemptedAt)
        };

        store.Save(custom);
        var loaded = store.Load();
        Assert.Equal(custom.Api, loaded.Api);
        Assert.Equal(ActivePersonaSelection.Custom.Instance, loaded.Persona.Selection);
        Assert.Equal("Translate like a release note", loaded.Persona.CustomText);
        Assert.Equal(custom.Translation, loaded.Translation);
        Assert.Equal(custom.Ui, loaded.Ui);
        Assert.Equal(custom.Update, loaded.Update);
        Assert.Equal(attemptedAt, loaded.Update.LastAttemptUtc);

        // Unknown legacy preset falls back to ComputerScience cleanly
        File.WriteAllText(path, """
            {
              "persona": {
                "selection": { "preset": { "_0": "legacyRemovedPreset" } }
              }
            }
            """);
        var migrated = store.Load();
        Assert.Equal(new ActivePersonaSelection.Preset(PersonaPreset.ComputerScience), migrated.Persona.Selection);
        Assert.Equal(HotkeyBinding.DefaultColloquial, migrated.Hotkeys.Colloquial);
        Assert.True(migrated.Update.AutoCheckEnabled);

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

    [Fact]
    public void LoadPreservesCustomHotkeysFromLegacyTwoSlotConfig()
    {
        var path = Path.Combine(_tempDir, "config.json");
        File.WriteAllText(path, """
            {
              "hotkeys": {
                "colloquial": { "virtualKeyCode": 65, "modifiers": 1 },
                "persona": { "virtualKeyCode": 66, "modifiers": 4 }
              }
            }
            """);

        var hotkeys = new ConfigStore(path).Load().Hotkeys;

        Assert.Equal(new HotkeyBinding(0x41, HotkeyModifiers.Alt), hotkeys.Colloquial);
        Assert.Equal(new HotkeyBinding(0x42, HotkeyModifiers.Shift), hotkeys.Persona);
        Assert.Equal(HotkeyBinding.DefaultPopup, hotkeys.Popup);
    }

    [Theory]
    [InlineData("colloquial", """{ "virtualKeyCode": 65, "modifiers": 0 }""")]
    [InlineData("persona", """{ "virtualKeyCode": 17, "modifiers": 2 }""")]
    [InlineData("popup", """{ "virtualKeyCode": "bad", "modifiers": 2 }""")]
    [InlineData("popup", "null")]
    public void LoadOnlyDefaultsTheInvalidHotkeySlot(string invalidSlot, string invalidBinding)
    {
        var path = Path.Combine(_tempDir, "config.json");
        var colloquial = new HotkeyBinding(0x41, HotkeyModifiers.Alt);
        var persona = new HotkeyBinding(0x42, HotkeyModifiers.Shift);
        var popup = new HotkeyBinding(0x43, HotkeyModifiers.Win);
        var bindings = new Dictionary<string, JsonElement>
        {
            ["colloquial"] = JsonSerializer.SerializeToElement(colloquial),
            ["persona"] = JsonSerializer.SerializeToElement(persona),
            ["popup"] = JsonSerializer.SerializeToElement(popup)
        };
        bindings[invalidSlot] = JsonSerializer.Deserialize<JsonElement>(invalidBinding);
        File.WriteAllText(path, JsonSerializer.Serialize(new { hotkeys = bindings }));

        var hotkeys = new ConfigStore(path).Load().Hotkeys;

        Assert.Equal(invalidSlot == "colloquial" ? HotkeyBinding.DefaultColloquial : colloquial, hotkeys.Colloquial);
        Assert.Equal(invalidSlot == "persona" ? HotkeyBinding.DefaultPersona : persona, hotkeys.Persona);
        Assert.Equal(invalidSlot == "popup" ? HotkeyBinding.DefaultPopup : popup, hotkeys.Popup);
    }

    [Fact]
    public void PersonaConfigCustomizeResetAndResolveWorkCorrectly()
    {
        var persona = PersonaConfig.Default;
        Assert.False(persona.CanResetActivePrompt);
        Assert.Equal(PersonaPreset.ComputerScience.DefaultInstruction(), persona.ActiveEditorText);

        persona = persona.WithActiveEditorText("Custom CS style");
        Assert.True(persona.IsPromptCustomized(PersonaPreset.ComputerScience));
        Assert.True(persona.CanResetActivePrompt);

        var mode = Assert.IsType<TranslationMode.Persona>(persona.ResolvedMode);
        Assert.Equal("计算机", mode.Label);
        Assert.Equal("Custom CS style", mode.Instruction);

        persona = persona.WithResetActivePrompt();
        Assert.False(persona.CanResetActivePrompt);
        Assert.Equal(PersonaPreset.ComputerScience.DefaultInstruction(), persona.ActiveEditorText);

        // Empty custom falls back to colloquial
        var emptyCustom = persona with { Selection = ActivePersonaSelection.Custom.Instance, CustomText = "   " };
        Assert.IsType<TranslationMode.Colloquial>(emptyCustom.ResolvedMode);
    }
}

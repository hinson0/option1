using System.ComponentModel;
using System.Diagnostics;
using System.Runtime.CompilerServices;
using Option1.App.Services;
using Option1.Core;

namespace Option1.App.ViewModels;

public enum SettingsTab
{
    QuickTranslate,
    Languages,
    Prompts,
    Model,
    General
}

public sealed class MainViewModel : INotifyPropertyChanged
{
    private readonly ConfigStore _configStore;
    private readonly Action<AppConfig> _onConfigChanged;
    private readonly Action _onSuspendHotkeys;
    private readonly Action _onResumeHotkeys;
    private readonly Action<bool> _onSetLaunchAtLogin;
    private readonly Func<bool> _getLaunchAtLogin;
    private readonly ITranslator _translator;
    private readonly AppUpdater _updater;
    private readonly Action _onQuit;

    private AppConfig _config;
    private ActivePersonaSelection _editingSelection;
    private SettingsTab _selectedTab = SettingsTab.QuickTranslate;
    private string? _hotkeyError;
    private bool _launchAtLogin;
    private bool _isTestingConnection;
    private string? _connectionTestMessage;
    private bool _connectionTestSuccess;
    private AppUpdateStatus _updateStatus = AppUpdateStatus.Idle.Instance;

    public event PropertyChangedEventHandler? PropertyChanged;

    internal MainViewModel(
        ConfigStore configStore,
        AppConfig initialConfig,
        ITranslator translator,
        AppUpdater updater,
        Func<bool> getLaunchAtLogin,
        Action<bool> onSetLaunchAtLogin,
        Action<AppConfig> onConfigChanged,
        Action onSuspendHotkeys,
        Action onResumeHotkeys,
        Action onQuit)
    {
        _configStore = configStore;
        _config = initialConfig;
        _editingSelection = initialConfig.Persona.InPlaceSelection;
        _translator = translator;
        _updater = updater;
        _getLaunchAtLogin = getLaunchAtLogin;
        _onSetLaunchAtLogin = onSetLaunchAtLogin;
        _onConfigChanged = onConfigChanged;
        _onSuspendHotkeys = onSuspendHotkeys;
        _onResumeHotkeys = onResumeHotkeys;
        _onQuit = onQuit;
        _launchAtLogin = getLaunchAtLogin();
        _updateStatus = updater.Status;
    }

    public AppConfig Config => _config;

    public SettingsTab SelectedTab
    {
        get => _selectedTab;
        set
        {
            if (_selectedTab == value) return;
            _selectedTab = value;
            OnPropertyChanged();
            OnPropertyChanged(nameof(SelectedTabTitle));
        }
    }

    public string SelectedTabTitle => SelectedTab switch
    {
        SettingsTab.QuickTranslate => "快捷翻译",
        SettingsTab.Languages => "翻译语言",
        SettingsTab.Prompts => "提示词",
        SettingsTab.Model => "大模型",
        SettingsTab.General => "通用与外观",
        _ => "快捷翻译"
    };

    public string? HotkeyError
    {
        get => _hotkeyError;
        set
        {
            if (_hotkeyError == value) return;
            _hotkeyError = value;
            OnPropertyChanged();
            OnPropertyChanged(nameof(HasHotkeyError));
            OnPropertyChanged(nameof(ReadinessLabel));
            OnPropertyChanged(nameof(IsReady));
        }
    }

    public bool HasHotkeyError => !string.IsNullOrWhiteSpace(_hotkeyError);

    public bool IsApiConfigured => !string.IsNullOrEmpty(_config.Api.ResolveApiKey());
    public bool IsUsingEnvApiKey =>
        string.IsNullOrWhiteSpace(_config.Api.ApiKey) &&
        !string.IsNullOrEmpty(_config.Api.ResolveApiKey());

    public bool IsReady => IsApiConfigured && !HasHotkeyError;

    public string ReadinessLabel => !IsApiConfigured
        ? "未配置 API Key"
        : HasHotkeyError
            ? "快捷键冲突"
            : $"{TargetLanguageDisplayName} · {_config.Hotkeys.InPlace.CompactDisplayString}";

    public HotkeyBinding InPlaceBinding => _config.Hotkeys.InPlace;
    public HotkeyBinding PopupBinding => _config.Hotkeys.Popup;

    public TranslationLanguage NativeLanguage
    {
        get => _config.Translation.NativeLanguage;
        set
        {
            if (_config.Translation.NativeLanguage == value) return;
            UpdateConfig(_config with { Translation = _config.Translation.WithNativeLanguage(value) });
        }
    }

    public TargetLanguageChoice TargetLanguage
    {
        get => _config.Translation.EffectiveTargetChoice;
        set
        {
            if (_config.Translation.EffectiveTargetChoice == value) return;
            UpdateConfig(_config with { Translation = _config.Translation with { TargetLanguage = value } });
        }
    }

    public string CustomTargetLanguage
    {
        get => _config.Translation.CustomTargetLanguage;
        set
        {
            var next = ResolvedTargetLanguage.SanitizeCustomName(value);
            if (_config.Translation.CustomTargetLanguage == next) return;
            UpdateConfig(_config with { Translation = _config.Translation with { CustomTargetLanguage = next } });
        }
    }

    public ResolvedTargetLanguage ResolvedTargetLanguage => _config.Translation.ResolvedTargetLanguage;
    public string TargetLanguageDisplayName => ResolvedTargetLanguage.DisplayName;
    public bool HasNonEmptyCustomTargetLanguage => _config.Translation.HasNonEmptyCustomTargetLanguage;

    public TranslationDirection Direction
    {
        get => _config.Translation.Direction;
        set => UpdateConfig(_config with { Translation = _config.Translation with { Direction = value } });
    }

    public bool ShowCardOnReadOnly
    {
        get => _config.Translation.ShowCardOnReadOnly;
        set => UpdateConfig(_config with { Translation = _config.Translation with { ShowCardOnReadOnly = value } });
    }

    public ActivePersonaSelection InPlaceSelection
    {
        get => _config.Persona.InPlaceSelection;
        set
        {
            if (InPlaceSelection == value) return;
            UpdateConfig(_config with { Persona = _config.Persona with { InPlaceSelection = value } });
            OnPropertyChanged();
            OnPropertyChanged(nameof(InPlaceStyleDisplayName));
        }
    }

    public ActivePersonaSelection PopupSelection
    {
        get => _config.Persona.PopupSelection;
        set
        {
            if (PopupSelection == value) return;
            UpdateConfig(_config with { Persona = _config.Persona with { PopupSelection = value } });
            OnPropertyChanged();
            OnPropertyChanged(nameof(PopupStyleDisplayName));
        }
    }

    public ActivePersonaSelection EditingSelection
    {
        get => _editingSelection;
        set
        {
            if (_editingSelection == value) return;
            _editingSelection = value;
            OnPropertyChanged();
            OnPropertyChanged(nameof(EditingStyleDisplayName));
            OnPropertyChanged(nameof(EditingPromptText));
            OnPropertyChanged(nameof(CanResetEditingPrompt));
        }
    }

    public static string FormatStyleDisplayName(ActivePersonaSelection selection) => selection switch
    {
        ActivePersonaSelection.Preset p => p.Value.DisplayName(),
        ActivePersonaSelection.Custom => "自定义",
        _ => throw new ArgumentOutOfRangeException(nameof(selection))
    };

    public string InPlaceStyleDisplayName => FormatStyleDisplayName(InPlaceSelection);
    public string PopupStyleDisplayName => FormatStyleDisplayName(PopupSelection);
    public string EditingStyleDisplayName => FormatStyleDisplayName(EditingSelection);

    public string EditingPromptText
    {
        get => _config.Persona.EditorTextFor(EditingSelection);
        set
        {
            if (EditingPromptText == value) return;
            UpdateConfig(_config with { Persona = _config.Persona.WithEditorText(value, EditingSelection) });
            OnPropertyChanged();
            OnPropertyChanged(nameof(CanResetEditingPrompt));
        }
    }

    public bool CanResetEditingPrompt => _config.Persona.CanResetPromptFor(EditingSelection);

    public string ApiKey
    {
        get => _config.Api.ApiKey;
        set
        {
            UpdateConfig(_config with { Api = _config.Api with { ApiKey = value } });
            OnPropertyChanged(nameof(IsApiConfigured));
            OnPropertyChanged(nameof(IsUsingEnvApiKey));
            OnPropertyChanged(nameof(ReadinessLabel));
            OnPropertyChanged(nameof(IsReady));
        }
    }

    public string BaseUrl
    {
        get => _config.Api.BaseUrl;
        set
        {
            UpdateConfig(_config with { Api = _config.Api with { BaseUrl = value } });
            OnPropertyChanged(nameof(IsApiConfigured));
            OnPropertyChanged(nameof(IsUsingEnvApiKey));
            OnPropertyChanged(nameof(ReadinessLabel));
            OnPropertyChanged(nameof(IsReady));
        }
    }

    public string Model
    {
        get => _config.Api.Model;
        set => UpdateConfig(_config with { Api = _config.Api with { Model = value } });
    }

    public AppAppearance Appearance
    {
        get => _config.Ui.Appearance;
        set => UpdateConfig(_config with { Ui = _config.Ui with { Appearance = value } });
    }

    public TrayClickAction TrayClickAction
    {
        get => _config.Ui.TrayClickAction;
        set => UpdateConfig(_config with { Ui = _config.Ui with { TrayClickAction = value } });
    }

    public HudPosition HudPosition
    {
        get => _config.Ui.HudPosition;
        set => UpdateConfig(_config with { Ui = _config.Ui with { HudPosition = value } });
    }

    public bool LaunchAtLogin
    {
        get => _launchAtLogin;
        set
        {
            try
            {
                _onSetLaunchAtLogin(value);
                _launchAtLogin = _getLaunchAtLogin();
            }
            catch
            {
                _launchAtLogin = _getLaunchAtLogin();
            }
            OnPropertyChanged();
        }
    }

    public bool AutoCheckUpdates
    {
        get => _config.Update.AutoCheckEnabled;
        set => UpdateConfig(_config with { Update = _config.Update with { AutoCheckEnabled = value } });
    }

    public bool IsTestingConnection
    {
        get => _isTestingConnection;
        private set { _isTestingConnection = value; OnPropertyChanged(); }
    }

    public string? ConnectionTestMessage
    {
        get => _connectionTestMessage;
        private set { _connectionTestMessage = value; OnPropertyChanged(); }
    }

    public bool ConnectionTestSuccess
    {
        get => _connectionTestSuccess;
        private set { _connectionTestSuccess = value; OnPropertyChanged(); }
    }

    public string CurrentVersionDisplay => _updater.CurrentVersionDisplay;

    public AppUpdateStatus UpdateStatus
    {
        get => _updateStatus;
        set
        {
            _updateStatus = value;
            OnPropertyChanged();
            OnPropertyChanged(nameof(HasUpdateAvailable));
            OnPropertyChanged(nameof(AvailableUpdateBadgeText));
        }
    }

    public bool HasUpdateAvailable => _updateStatus.AvailableRelease is not null;
    public string AvailableUpdateBadgeText => _updateStatus.AvailableRelease is { } rel
        ? $"发现新版本 {rel.Version.DisplayString}"
        : "";

    public void SuspendHotkeys() => _onSuspendHotkeys();
    public void ResumeHotkeys() => _onResumeHotkeys();

    public void CommitInPlaceHotkey(HotkeyBinding candidate)
    {
        var err = candidate.Validate(PopupBinding);
        if (err is not null)
        {
            HotkeyError = err.Value.Message();
            return;
        }
        HotkeyError = null;
        UpdateConfig(_config with { Hotkeys = _config.Hotkeys with { InPlace = candidate } });
    }

    public void CommitPopupHotkey(HotkeyBinding candidate)
    {
        var err = candidate.Validate(InPlaceBinding);
        if (err is not null)
        {
            HotkeyError = err.Value.Message();
            return;
        }
        HotkeyError = null;
        UpdateConfig(_config with { Hotkeys = _config.Hotkeys with { Popup = candidate } });
    }

    public void ResetInPlaceHotkey() => CommitInPlaceHotkey(HotkeyBinding.DefaultInPlace);
    public void ResetPopupHotkey() => CommitPopupHotkey(HotkeyBinding.DefaultPopup);

    public void ResetEditingPrompt()
    {
        UpdateConfig(_config with { Persona = _config.Persona.WithResetPromptFor(EditingSelection) });
        OnPropertyChanged(nameof(EditingPromptText));
        OnPropertyChanged(nameof(CanResetEditingPrompt));
    }

    public async Task TestConnectionAsync()
    {
        if (IsTestingConnection) return;
        IsTestingConnection = true;
        ConnectionTestMessage = "正在测试连接…";
        ConnectionTestSuccess = false;

        var sw = Stopwatch.StartNew();
        try
        {
            var nativeLang = _config.Translation.NativeLanguage;
            var targetLang = _config.Translation.ResolvedTargetLanguage;
            var sampleInput = nativeLang == TranslationLanguage.English ? "Hello, connection test" : "你好，测试连接";
            var output = await _translator.TranslateAsync(
                sampleInput,
                new TranslationMode.Colloquial(),
                _config.Translation.Direction,
                nativeLang,
                targetLang,
                _config.Api);
            sw.Stop();
            ConnectionTestSuccess = true;
            ConnectionTestMessage = $"连接成功（{sw.Elapsed.TotalSeconds:F2}s）：{output}";
        }
        catch (Option1Exception ex)
        {
            ConnectionTestSuccess = false;
            ConnectionTestMessage = ex.Kind == Option1ErrorKind.ApiError
                ? $"接口错误 ({ex.StatusCode})：{ex.Detail}"
                : $"{ex.HudMessage} {ex.Detail}".Trim();
        }
        catch (Exception ex)
        {
            ConnectionTestSuccess = false;
            ConnectionTestMessage = $"测试失败：{ex.Message}";
        }
        finally
        {
            IsTestingConnection = false;
        }
    }

    public void CheckForUpdatesNow()
    {
        _updater.CheckForUpdates(userInitiated: true, RecordLastUpdateCheck);
    }

    public void RecordLastUpdateCheck(DateTimeOffset checkedAt)
    {
        UpdateConfig(_config with { Update = _config.Update with { LastCheckUtc = checkedAt } });
    }

    public void RecordLastUpdateAttempt(DateTimeOffset attemptedAt)
    {
        UpdateConfig(_config with { Update = _config.Update with { LastAttemptUtc = attemptedAt } });
    }

    public void InstallAvailableUpdate()
    {
        if (_updateStatus.AvailableRelease is { } release)
        {
            _updater.InstallUpdate(release);
        }
    }

    public void OpenReleasePage()
    {
        var url = _updateStatus switch
        {
            AppUpdateStatus.Failed f => f.ReleaseUrl,
            _ => _updateStatus.AvailableRelease?.HtmlUrl
        };
        _updater.OpenReleasePage(url);
    }

    public void QuitApplication() => _onQuit();

    private void UpdateConfig(AppConfig next)
    {
        _config = next;
        try
        {
            _configStore.Save(next);
        }
        catch
        {
        }
        _onConfigChanged(next);
        OnPropertyChanged(nameof(InPlaceBinding));
        OnPropertyChanged(nameof(PopupBinding));
        OnPropertyChanged(nameof(NativeLanguage));
        OnPropertyChanged(nameof(TargetLanguage));
        OnPropertyChanged(nameof(CustomTargetLanguage));
        OnPropertyChanged(nameof(ResolvedTargetLanguage));
        OnPropertyChanged(nameof(TargetLanguageDisplayName));
        OnPropertyChanged(nameof(HasNonEmptyCustomTargetLanguage));
        OnPropertyChanged(nameof(Direction));
        OnPropertyChanged(nameof(ShowCardOnReadOnly));
        OnPropertyChanged(nameof(Appearance));
        OnPropertyChanged(nameof(TrayClickAction));
        OnPropertyChanged(nameof(HudPosition));
        OnPropertyChanged(nameof(AutoCheckUpdates));
        OnPropertyChanged(nameof(ReadinessLabel));
        OnPropertyChanged(nameof(IsReady));
    }

    private void OnPropertyChanged([CallerMemberName] string? propertyName = null) =>
        PropertyChanged?.Invoke(this, new PropertyChangedEventArgs(propertyName));
}

using System.ComponentModel;
using System.Diagnostics;
using System.Runtime.CompilerServices;
using Option1.App.Services;
using Option1.Core;

namespace Option1.App.ViewModels;

public enum SettingsTab
{
    QuickTranslate,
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
            : $"就绪 · {_config.Hotkeys.Colloquial.CompactDisplayString}";

    public HotkeyBinding ColloquialBinding => _config.Hotkeys.Colloquial;
    public HotkeyBinding PersonaBinding => _config.Hotkeys.Persona;
    public HotkeyBinding PopupBinding => _config.Hotkeys.Popup;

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

    public ActivePersonaSelection PersonaSelection
    {
        get => _config.Persona.Selection;
        set
        {
            UpdateConfig(_config with { Persona = _config.Persona with { Selection = value } });
            OnPropertyChanged(nameof(ActivePromptText));
            OnPropertyChanged(nameof(CanResetActivePrompt));
            OnPropertyChanged(nameof(ActivePersonaDisplayName));
        }
    }

    public string ActivePersonaDisplayName => _config.Persona.Selection switch
    {
        ActivePersonaSelection.Preset p => p.Value.DisplayName(),
        ActivePersonaSelection.Custom => "自定义",
        _ => "计算机"
    };

    public string ActivePromptText
    {
        get => _config.Persona.ActiveEditorText;
        set
        {
            UpdateConfig(_config with { Persona = _config.Persona.WithActiveEditorText(value) });
            OnPropertyChanged(nameof(CanResetActivePrompt));
        }
    }

    public bool CanResetActivePrompt => _config.Persona.CanResetActivePrompt;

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

    public void CommitColloquialHotkey(HotkeyBinding candidate)
    {
        var err = candidate.Validate(new[] { _config.Hotkeys.Persona, _config.Hotkeys.Popup });
        if (err is not null)
        {
            HotkeyError = err.Value.Message();
            return;
        }
        HotkeyError = null;
        UpdateConfig(_config with { Hotkeys = _config.Hotkeys with { Colloquial = candidate } });
    }

    public void CommitPersonaHotkey(HotkeyBinding candidate)
    {
        var err = candidate.Validate(new[] { _config.Hotkeys.Colloquial, _config.Hotkeys.Popup });
        if (err is not null)
        {
            HotkeyError = err.Value.Message();
            return;
        }
        HotkeyError = null;
        UpdateConfig(_config with { Hotkeys = _config.Hotkeys with { Persona = candidate } });
    }

    public void CommitPopupHotkey(HotkeyBinding candidate)
    {
        var err = candidate.Validate(new[] { _config.Hotkeys.Colloquial, _config.Hotkeys.Persona });
        if (err is not null)
        {
            HotkeyError = err.Value.Message();
            return;
        }
        HotkeyError = null;
        UpdateConfig(_config with { Hotkeys = _config.Hotkeys with { Popup = candidate } });
    }

    public void ResetColloquialHotkey() => CommitColloquialHotkey(HotkeyBinding.DefaultColloquial);
    public void ResetPersonaHotkey() => CommitPersonaHotkey(HotkeyBinding.DefaultPersona);
    public void ResetPopupHotkey() => CommitPopupHotkey(HotkeyBinding.DefaultPopup);

    public void ResetActivePrompt()
    {
        UpdateConfig(_config with { Persona = _config.Persona.WithResetActivePrompt() });
        OnPropertyChanged(nameof(ActivePromptText));
        OnPropertyChanged(nameof(CanResetActivePrompt));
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
            var output = await _translator.TranslateAsync(
                "你好，测试连接",
                new TranslationMode.Colloquial(),
                TranslationDirection.ToEnglish,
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
        OnPropertyChanged(nameof(ColloquialBinding));
        OnPropertyChanged(nameof(PersonaBinding));
        OnPropertyChanged(nameof(PopupBinding));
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

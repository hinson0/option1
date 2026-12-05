using System.Diagnostics;
using System.Windows;
using Microsoft.Win32;
using Option1.App.Services;
using Option1.App.Themes;
using Option1.App.ViewModels;
using Option1.App.Views;
using Option1.Core;

namespace Option1.App;

public partial class App : Application
{
    private const string SingletonMutexName = @"Local\option1-windows-singleton";

    private Mutex? _singletonMutex;
    private NativeMessageWindow? _messageWindow;
    private HotkeyManager? _hotkeyManager;
    private TrayIconManager? _trayIcon;
    private StatusHUDWindow? _statusHud;
    private TranslationResultWindow? _resultWindow;
    private MainWindow? _mainWindow;
    private MainViewModel? _viewModel;
    private AppUpdater? _updater;
    private TranslationCoordinator? _coordinator;
    private ConfigStore? _configStore;
    private TranslationClient? _translator;
    private AppConfig? _lastAppliedConfig;
    private Task _resultWindowFocusRestored = Task.CompletedTask;
    private int _hotkeyTriggerVersion;

    protected override void OnStartup(StartupEventArgs e)
    {
        base.OnStartup(e);

        _singletonMutex = new Mutex(initiallyOwned: true, SingletonMutexName, out var createdNew);
        if (!createdNew)
        {
            NativeMessageWindow.BroadcastShowMainWindow();
            _singletonMutex.Dispose();
            _singletonMutex = null;
            Shutdown();
            return;
        }

        _configStore = new ConfigStore();
        var config = _configStore.Load();

        ThemeManager.Apply(config.Ui.Appearance);

        _messageWindow = new NativeMessageWindow();
        _hotkeyManager = new HotkeyManager(_messageWindow);
        _trayIcon = new TrayIconManager(_messageWindow);
        _statusHud = new StatusHUDWindow { PositionMode = config.Ui.HudPosition };

        var clipboard = new ClipboardSnapshot(Dispatcher);
        var interactor = new SystemTextInteractor(Dispatcher);
        _translator = new TranslationClient();

        _resultWindow = new TranslationResultWindow(clipboard)
        {
            RetranslateHandler = RetranslateInCardAsync
        };

        _coordinator = new TranslationCoordinator(
            interactor,
            clipboard,
            _translator,
            _statusHud,
            _resultWindow);

        _updater = new AppUpdater(
            onStatusChanged: OnUpdateStatusChanged,
            onRequestShutdown: ExitApplication,
            onBeforeLaunchInstaller: PrepareForInstallerHandoff);

        _viewModel = new MainViewModel(
            _configStore,
            config,
            _translator,
            _updater,
            getLaunchAtLogin: LaunchAtLoginManager.IsEnabled,
            onSetLaunchAtLogin: LaunchAtLoginManager.SetEnabled,
            onConfigChanged: ApplyRuntimeConfig,
            onSuspendHotkeys: () => _hotkeyManager.Suspend(),
            onResumeHotkeys: () =>
            {
                var err = _hotkeyManager.Resume();
                if (_viewModel is not null)
                {
                    _viewModel.HotkeyError = err;
                }
            },
            onQuit: ExitApplication);

        _mainWindow = new MainWindow();
        _mainWindow.Bind(_viewModel);

        WireEvents();
        ApplyRuntimeConfig(config);
        SystemEvents.UserPreferenceChanged += OnSystemUserPreferenceChanged;

        _updater.StartScheduledChecks(
            policyProvider: () =>
            {
                var update = (_viewModel?.Config ?? AppConfig.Default).Update;
                return (update.AutoCheckEnabled, update.LastCheckUtc, update.LastAttemptUtc);
            },
            onAutoAttempt: attemptedAt =>
            {
                // Wait for the UI-thread save before starting the background check.
                Dispatcher.InvokeAsync(() => _viewModel?.RecordLastUpdateAttempt(attemptedAt))
                    .Task.GetAwaiter().GetResult();
            },
            onCheckSucceeded: checkedAt => _viewModel?.RecordLastUpdateCheck(checkedAt));

        if (!_viewModel.IsApiConfigured || _viewModel.HasHotkeyError)
        {
            _mainWindow.SelectTabAndPresent(_viewModel.IsApiConfigured ? SettingsTab.QuickTranslate : SettingsTab.Model);
        }
    }

    private void WireEvents()
    {
        if (_messageWindow is null || _hotkeyManager is null || _trayIcon is null || _statusHud is null)
        {
            return;
        }

        _messageWindow.ShowMainWindowRequested += () =>
            Dispatcher.InvokeAsync(() => _mainWindow?.SelectTabAndPresent(SettingsTab.QuickTranslate));

        _trayIcon.PreferOpenMainOnLeftClick = () =>
            _viewModel?.Config.Ui.TrayClickAction == TrayClickAction.OpenMainWindow;
        _trayIcon.OpenMainWindowRequested += () =>
            Dispatcher.InvokeAsync(() => _mainWindow?.SelectTabAndPresent(SettingsTab.QuickTranslate));
        _trayIcon.OpenUpdateSectionRequested += () =>
            Dispatcher.InvokeAsync(() => _mainWindow?.SelectTabAndPresent(SettingsTab.General));
        _trayIcon.QuitRequested += ExitApplication;

        _hotkeyManager.ColloquialTriggered += TriggerColloquial;
        _hotkeyManager.PersonaTriggered += TriggerPersona;
        _hotkeyManager.PopupTriggered += TriggerPopup;

        _statusHud.BusyStateChanged += busy =>
        {
            var cfg = _viewModel?.Config ?? AppConfig.Default;
            _trayIcon?.UpdateState(
                cfg.Hotkeys.Colloquial.CompactDisplayString,
                cfg.Hotkeys.Persona.CompactDisplayString,
                cfg.Hotkeys.Popup.CompactDisplayString,
                _viewModel?.ActivePersonaDisplayName ?? "计算机",
                _updater?.Status.AvailableRelease?.Version.DisplayString,
                busy);
        };
    }

    private async void TriggerColloquial()
    {
        if (_viewModel is null) return;
        await TriggerTranslationAsync(_viewModel.Config.Persona.ResolvedColloquialMode, TranslationPresentation.Auto);
    }

    private async void TriggerPersona()
    {
        if (_viewModel is null) return;
        await TriggerTranslationAsync(_viewModel.Config.Persona.ResolvedMode, TranslationPresentation.Auto);
    }

    private async void TriggerPopup()
    {
        if (_viewModel is null) return;
        await TriggerTranslationAsync(_viewModel.Config.Persona.ResolvedMode, TranslationPresentation.ResultCard);
    }

    private async Task TriggerTranslationAsync(TranslationMode mode, TranslationPresentation presentation)
    {
        if (_coordinator is null || _viewModel is null) return;
        var cfg = _viewModel.Config;
        var triggerVersion = ++_hotkeyTriggerVersion;

        try
        {
            // A hotkey pressed while focus is being restored shares the existing wait.
            if (_resultWindowFocusRestored.IsCompleted)
            {
                _resultWindowFocusRestored = _resultWindow is { IsVisible: true } resultWindow
                    ? RestoreHostFocusAsync(resultWindow)
                    : Task.CompletedTask;
            }
            await _resultWindowFocusRestored;
            if (triggerVersion != _hotkeyTriggerVersion) return;

            await _coordinator.TriggerAsync(mode, cfg, presentation: presentation);
        }
        catch (Exception ex)
        {
            Trace.TraceError("Translation hotkey failed: {0}", ex);
        }

        static async Task RestoreHostFocusAsync(TranslationResultWindow resultWindow)
        {
            await resultWindow.HideAsync();
            await Task.Delay(60);
        }
    }

    private async Task<(string Translated, double ElapsedSeconds, string ModelName)> RetranslateInCardAsync(
        string sourceText,
        ActivePersonaSelection selection,
        TranslationDirection direction,
        CancellationToken cancellationToken)
    {
        if (_translator is null || _viewModel is null)
        {
            throw new Option1Exception(Option1ErrorKind.InvalidResponse);
        }

        var cfg = _viewModel.Config;
        var updatedPersona = cfg.Persona with { Selection = selection };
        var sw = Stopwatch.StartNew();
        var translated = await _translator.TranslateAsync(
            sourceText,
            updatedPersona.ResolvedMode,
            direction,
            cfg.Api,
            cancellationToken);
        sw.Stop();

        var trimmedModel = (cfg.Api.Model ?? string.Empty).Trim();
        var effectiveModel = string.IsNullOrEmpty(trimmedModel) ? ApiConfig.DefaultModel : trimmedModel;
        return (translated, sw.Elapsed.TotalSeconds, effectiveModel);
    }

    private void OnSystemUserPreferenceChanged(object sender, UserPreferenceChangedEventArgs e)
    {
        if (e.Category != UserPreferenceCategory.General) return;
        Dispatcher.InvokeAsync(() =>
        {
            if (_viewModel?.Config.Ui.Appearance == AppAppearance.System)
            {
                ThemeManager.Apply(AppAppearance.System, _mainWindow);
            }
        });
    }

    private void ApplyRuntimeConfig(AppConfig cfg)
    {
        var prev = _lastAppliedConfig;
        if (prev is null || prev.Ui.Appearance != cfg.Ui.Appearance)
        {
            ThemeManager.Apply(cfg.Ui.Appearance, _mainWindow);
        }

        if (_statusHud is not null && (prev is null || prev.Ui.HudPosition != cfg.Ui.HudPosition))
        {
            _statusHud.PositionMode = cfg.Ui.HudPosition;
        }

        if (_hotkeyManager is not null && (prev is null || prev.Hotkeys != cfg.Hotkeys))
        {
            var err = _hotkeyManager.Apply(cfg.Hotkeys);
            if (_viewModel is not null)
            {
                _viewModel.HotkeyError = err;
            }
        }

        var prevLabel = prev is null ? null : ResolvePersonaDisplayName(prev.Persona.Selection);
        var nextLabel = _viewModel?.ActivePersonaDisplayName ?? ResolvePersonaDisplayName(cfg.Persona.Selection);
        if (prev is null || prev.Hotkeys != cfg.Hotkeys || prevLabel != nextLabel)
        {
            _trayIcon?.UpdateState(
                cfg.Hotkeys.Colloquial.CompactDisplayString,
                cfg.Hotkeys.Persona.CompactDisplayString,
                cfg.Hotkeys.Popup.CompactDisplayString,
                nextLabel,
                _updater?.Status.AvailableRelease?.Version.DisplayString,
                isBusy: false);
        }

        _lastAppliedConfig = cfg;
    }

    private static string ResolvePersonaDisplayName(ActivePersonaSelection selection) => selection switch
    {
        ActivePersonaSelection.Preset p => p.Value.DisplayName(),
        ActivePersonaSelection.Custom => "自定义",
        _ => "计算机"
    };

    private void PrepareForInstallerHandoff()
    {
        _hotkeyManager?.Dispose();
        _hotkeyManager = null;

        _trayIcon?.Dispose();
        _trayIcon = null;

        if (_singletonMutex is not null)
        {
            try { _singletonMutex.ReleaseMutex(); } catch { }
            _singletonMutex.Dispose();
            _singletonMutex = null;
        }
    }

    private void OnUpdateStatusChanged(AppUpdateStatus status)
    {
        if (_viewModel is not null)
        {
            _viewModel.UpdateStatus = status;
            var cfg = _viewModel.Config;
            _trayIcon?.UpdateState(
                cfg.Hotkeys.Colloquial.CompactDisplayString,
                cfg.Hotkeys.Persona.CompactDisplayString,
                cfg.Hotkeys.Popup.CompactDisplayString,
                _viewModel.ActivePersonaDisplayName,
                status.AvailableRelease?.Version.DisplayString,
                isBusy: false);
        }
    }

    private void ExitApplication()
    {
        SystemEvents.UserPreferenceChanged -= OnSystemUserPreferenceChanged;

        _updater?.Dispose();
        _updater = null;

        _hotkeyManager?.Dispose();
        _hotkeyManager = null;

        _trayIcon?.Dispose();
        _trayIcon = null;

        _resultWindow?.Close();
        _statusHud?.Close();
        _mainWindow?.PrepareForExit();

        _messageWindow?.Dispose();
        _messageWindow = null;

        if (_singletonMutex is not null)
        {
            try { _singletonMutex.ReleaseMutex(); } catch { }
            _singletonMutex.Dispose();
            _singletonMutex = null;
        }

        Shutdown();
    }

    protected override void OnExit(ExitEventArgs e)
    {
        SystemEvents.UserPreferenceChanged -= OnSystemUserPreferenceChanged;
        _updater?.Dispose();
        _hotkeyManager?.Dispose();
        _trayIcon?.Dispose();
        _messageWindow?.Dispose();
        if (_singletonMutex is not null)
        {
            try { _singletonMutex.ReleaseMutex(); } catch { }
            _singletonMutex.Dispose();
            _singletonMutex = null;
        }
        base.OnExit(e);
    }
}

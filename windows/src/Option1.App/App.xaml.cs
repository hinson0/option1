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
    private bool _isTranslationBusy;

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
        _trayIcon.TargetLanguageSelected += choice =>
            Dispatcher.InvokeAsync(() =>
            {
                if (_viewModel is null) return;
                _viewModel.TargetLanguage = choice;
                if (choice is TargetLanguageChoice.Custom && !_viewModel.HasNonEmptyCustomTargetLanguage)
                {
                    _mainWindow?.SelectTabAndPresent(SettingsTab.Languages);
                }
            });
        _trayIcon.QuitRequested += ExitApplication;

        _hotkeyManager.InPlaceTriggered += TriggerInPlace;
        _hotkeyManager.PopupTriggered += TriggerPopup;

        _statusHud.BusyStateChanged += busy =>
        {
            _isTranslationBusy = busy;
            RefreshTrayState();
        };
    }

    private async void TriggerInPlace()
    {
        if (_viewModel is null) return;
        await TriggerTranslationAsync(_viewModel.Config.Persona.ResolvedInPlaceMode, TranslationPresentation.Auto);
    }

    private async void TriggerPopup()
    {
        if (_viewModel is null) return;
        await TriggerTranslationAsync(_viewModel.Config.Persona.ResolvedPopupMode, TranslationPresentation.ResultCard);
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
        TranslationLanguage nativeLanguage,
        ResolvedTargetLanguage targetLanguage,
        CancellationToken cancellationToken)
    {
        if (_translator is null || _viewModel is null)
        {
            throw new Option1Exception(Option1ErrorKind.InvalidResponse);
        }

        var cfg = _viewModel.Config;
        var sw = Stopwatch.StartNew();
        var translated = await _translator.TranslateAsync(
            sourceText,
            cfg.Persona.ResolveMode(selection),
            direction,
            nativeLanguage,
            targetLanguage,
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

        if (prev is null || prev.Hotkeys != cfg.Hotkeys ||
            prev.Persona.InPlaceSelection != cfg.Persona.InPlaceSelection ||
            prev.Persona.PopupSelection != cfg.Persona.PopupSelection ||
            prev.Translation != cfg.Translation)
        {
            RefreshTrayState();
        }

        _lastAppliedConfig = cfg;
    }

    private void RefreshTrayState()
    {
        if (_viewModel is null) return;
        _trayIcon?.UpdateState(
            _viewModel.InPlaceBinding.CompactDisplayString,
            _viewModel.InPlaceStyleDisplayName,
            _viewModel.PopupBinding.CompactDisplayString,
            _viewModel.PopupStyleDisplayName,
            _viewModel.Config.Translation,
            _viewModel.UpdateStatus.AvailableRelease?.Version.DisplayString,
            _isTranslationBusy);
    }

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
            RefreshTrayState();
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

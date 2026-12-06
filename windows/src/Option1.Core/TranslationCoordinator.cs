using System.Diagnostics;

namespace Option1.Core;

public sealed record CapturedText(
    string Text,
    bool FromSelection,
    bool IsEditableTarget = true);

public sealed record TranslationCardPayload(
    string SourceText,
    string TranslatedText,
    TranslationMode Mode,
    string ModeLabel,
    string HotkeyDisplay,
    string ModelName,
    double ElapsedSeconds,
    TranslationDirection Direction,
    TranslationLanguage NativeLanguage = TranslationLanguage.SimplifiedChinese,
    TargetLanguageChoice? TargetLanguageChoice = null,
    string CustomTargetLanguage = "",
    ResolvedTargetLanguage? ResolvedTargetLanguage = null,
    TranslationPresentation Presentation = TranslationPresentation.Auto);

public interface IResultCardPresenter
{
    Task ShowResultAsync(TranslationCardPayload payload, CancellationToken cancellationToken = default);
    Task HideAsync(CancellationToken cancellationToken = default);
}

public interface IClipboardManager
{
    Task<object?> SnapshotAsync(CancellationToken cancellationToken = default);
    Task WriteStringAsync(string value, CancellationToken cancellationToken = default);
    Task RestoreAsync(object? snapshot, CancellationToken cancellationToken = default);
}

public interface ITextInteractor
{
    Task<(nint WindowHandle, int ProcessId)?> ForegroundWindowIdentityAsync(CancellationToken cancellationToken = default);
    Task<CapturedText?> CaptureSelectionOrWholeBoxAsync(CancellationToken cancellationToken = default);
    Task PasteAndSettleAsync(CancellationToken cancellationToken = default);
}

public interface IHudPresenter
{
    Task ShowTranslatingAsync(string label, CancellationToken cancellationToken = default);
    Task ShowErrorAsync(string message, CancellationToken cancellationToken = default);
    Task HideAsync(CancellationToken cancellationToken = default);
}

public sealed class TranslationCoordinator
{
    public const int MaxInputCharacters = 30_000;

    private readonly ITextInteractor _textInteractor;
    private readonly IClipboardManager _clipboard;
    private readonly ITranslator _translator;
    private readonly IHudPresenter _hud;
    private readonly IResultCardPresenter? _resultCard;

    private readonly object _gate = new();
    private CancellationTokenSource? _activeCts;
    private Task? _activeTask;
    private Guid? _activeRunId;
    private bool _hasSavedOriginalClipboard;
    private object? _savedOriginalClipboard;

    public TranslationCoordinator(
        ITextInteractor textInteractor,
        IClipboardManager clipboard,
        ITranslator translator,
        IHudPresenter hud,
        IResultCardPresenter? resultCard = null)
    {
        _textInteractor = textInteractor;
        _clipboard = clipboard;
        _translator = translator;
        _hud = hud;
        _resultCard = resultCard;
    }

    public Task TriggerAsync(
        TranslationMode mode,
        AppConfig config,
        IReadOnlyDictionary<string, string>? environment = null,
        TranslationPresentation presentation = TranslationPresentation.Auto)
    {
        CancellationTokenSource? prevCts;
        CancellationTokenSource nextCts;
        Guid runId;
        Task task;

        lock (_gate)
        {
            prevCts = _activeCts;
            nextCts = new CancellationTokenSource();
            runId = Guid.NewGuid();
            _activeCts = nextCts;
            _activeRunId = runId;
            task = ExecuteAsync(runId, mode, config, environment, nextCts.Token, presentation);
            _activeTask = task;
        }

        try
        {
            prevCts?.Cancel();
        }
        catch (ObjectDisposedException)
        {
        }

        return task;
    }

    public async Task CancelCurrentAsync()
    {
        CancellationTokenSource? prevCts;
        Task? prevTask;

        lock (_gate)
        {
            prevCts = _activeCts;
            prevTask = _activeTask;
            _activeCts = null;
            _activeRunId = null;
            _activeTask = null;
        }

        try
        {
            prevCts?.Cancel();
        }
        catch (ObjectDisposedException)
        {
        }

        if (prevTask is not null)
        {
            try
            {
                await prevTask.ConfigureAwait(false);
            }
            catch
            {
            }
        }

        await RestoreClipboardIfNeededAsync().ConfigureAwait(false);
        await _hud.HideAsync().ConfigureAwait(false);
    }

    private async Task ExecuteAsync(
        Guid runId,
        TranslationMode mode,
        AppConfig config,
        IReadOnlyDictionary<string, string>? environment,
        CancellationToken cancellationToken,
        TranslationPresentation presentation = TranslationPresentation.Auto)
    {
        try
        {
            // 1. Pre-flight API key check
            if (string.IsNullOrEmpty(config.Api.ResolveApiKey(environment)))
            {
                if (IsActive(runId))
                {
                    await RestoreClipboardIfNeededAsync().ConfigureAwait(false);
                    await _hud.ShowErrorAsync(Option1Exception.BuildHudMessage(Option1ErrorKind.MissingApiKey), CancellationToken.None)
                        .ConfigureAwait(false);
                }
                return;
            }

            // 2. Focus guard + preserve pre-trigger clipboard across rapid re-triggers
            var triggerFocus = await _textInteractor.ForegroundWindowIdentityAsync(cancellationToken).ConfigureAwait(false);
            if (!IsActive(runId) || cancellationToken.IsCancellationRequested) return;

            bool needsSnapshot;
            lock (_gate)
            {
                needsSnapshot = !_hasSavedOriginalClipboard;
            }
            if (needsSnapshot)
            {
                var snap = await _clipboard.SnapshotAsync(cancellationToken).ConfigureAwait(false);
                if (!IsActive(runId) || cancellationToken.IsCancellationRequested) return;
                lock (_gate)
                {
                    if (!_hasSavedOriginalClipboard)
                    {
                        _savedOriginalClipboard = snap;
                        _hasSavedOriginalClipboard = true;
                    }
                }
            }

            // 3. Selection-first capture (falls back to whole input box on editable targets)
            CapturedText? captured;
            try
            {
                captured = await _textInteractor.CaptureSelectionOrWholeBoxAsync(cancellationToken).ConfigureAwait(false);
            }
            catch (Option1Exception ex)
            {
                if (IsActive(runId))
                {
                    await RestoreClipboardIfNeededAsync().ConfigureAwait(false);
                    await _hud.ShowErrorAsync(ex.HudMessage, CancellationToken.None).ConfigureAwait(false);
                }
                return;
            }

            if (captured is null || string.IsNullOrWhiteSpace(captured.Text))
            {
                if (IsActive(runId))
                {
                    await RestoreClipboardIfNeededAsync().ConfigureAwait(false);
                    await _hud.ShowErrorAsync(Option1Exception.BuildHudMessage(Option1ErrorKind.EmptyInput), CancellationToken.None)
                        .ConfigureAwait(false);
                }
                return;
            }

            if (!IsActive(runId) || cancellationToken.IsCancellationRequested) return;

            if (captured.Text.Length > MaxInputCharacters)
            {
                if (IsActive(runId))
                {
                    await RestoreClipboardIfNeededAsync().ConfigureAwait(false);
                    await _hud.ShowErrorAsync($"选中文本过长（超过 {MaxInputCharacters} 字）", CancellationToken.None)
                        .ConfigureAwait(false);
                }
                return;
            }

            // 4. Show non-activating progress feedback and call translation API
            var resolvedTarget = config.Translation.ResolvedTargetLanguage;
            await _hud.ShowTranslatingAsync($"{resolvedTarget.DisplayName} · {mode.HudLabel}", cancellationToken).ConfigureAwait(false);
            if (!IsActive(runId) || cancellationToken.IsCancellationRequested) return;

            var sw = Stopwatch.StartNew();
            string translated;
            try
            {
                translated = await _translator.TranslateAsync(
                    captured.Text,
                    mode,
                    config.Translation.Direction,
                    config.Translation.NativeLanguage,
                    resolvedTarget,
                    config.Api,
                    cancellationToken).ConfigureAwait(false);
            }
            catch (OperationCanceledException)
            {
                if (IsActive(runId))
                {
                    await RestoreClipboardIfNeededAsync().ConfigureAwait(false);
                    await _hud.HideAsync(CancellationToken.None).ConfigureAwait(false);
                }
                return;
            }
            catch (Option1Exception ex)
            {
                if (IsActive(runId))
                {
                    await RestoreClipboardIfNeededAsync().ConfigureAwait(false);
                    await _hud.ShowErrorAsync(ex.HudMessage, CancellationToken.None).ConfigureAwait(false);
                }
                return;
            }
            catch (Exception ex)
            {
                if (IsActive(runId))
                {
                    await RestoreClipboardIfNeededAsync().ConfigureAwait(false);
                    await _hud.ShowErrorAsync(
                        Option1Exception.BuildHudMessage(Option1ErrorKind.NetworkFailure, ex.Message),
                        CancellationToken.None).ConfigureAwait(false);
                }
                return;
            }
            sw.Stop();

            if (!IsActive(runId) || cancellationToken.IsCancellationRequested) return;

            // 5. Restore the clipboard before presenting a result card.
            var shouldShowResultCard = presentation == TranslationPresentation.ResultCard
                || (!captured.IsEditableTarget && config.Translation.ShowCardOnReadOnly);
            // An explicit preview always skips pasting, even without a presenter.
            if (shouldShowResultCard && (presentation == TranslationPresentation.ResultCard || _resultCard is not null))
            {
                await RestoreClipboardIfNeededAsync().ConfigureAwait(false);
                var trimmedModel = (config.Api.Model ?? string.Empty).Trim();
                var hotkeyDisplay = presentation == TranslationPresentation.ResultCard
                    ? config.Hotkeys.Popup.CompactDisplayString
                    : config.Hotkeys.InPlace.CompactDisplayString;
                var payload = new TranslationCardPayload(
                    captured.Text,
                    translated,
                    mode,
                    mode.HudLabel,
                    hotkeyDisplay,
                    string.IsNullOrEmpty(trimmedModel) ? ApiConfig.DefaultModel : trimmedModel,
                    sw.Elapsed.TotalSeconds,
                    config.Translation.Direction,
                    config.Translation.NativeLanguage,
                    config.Translation.EffectiveTargetChoice,
                    config.Translation.CustomTargetLanguage,
                    resolvedTarget,
                    Presentation: presentation);

                if (IsActive(runId))
                {
                    await _hud.HideAsync(CancellationToken.None).ConfigureAwait(false);
                    if (_resultCard is not null && IsActive(runId))
                    {
                        await _resultCard.ShowResultAsync(payload, CancellationToken.None).ConfigureAwait(false);
                    }
                }
                return;
            }

            // 6. Editable target: verify user did not switch to a different window while waiting
            var currentFocus = await _textInteractor.ForegroundWindowIdentityAsync(cancellationToken).ConfigureAwait(false);
            if (!IsActive(runId) || cancellationToken.IsCancellationRequested) return;

            if (triggerFocus is not null && currentFocus != triggerFocus)
            {
                await RestoreClipboardIfNeededAsync().ConfigureAwait(false);
                await _hud.ShowErrorAsync(Option1Exception.BuildHudMessage(Option1ErrorKind.FocusChanged), CancellationToken.None)
                    .ConfigureAwait(false);
                return;
            }

            // 7. Write translation, paste in place, restore original clipboard, and hide HUD
            try
            {
                await _clipboard.WriteStringAsync(translated, cancellationToken).ConfigureAwait(false);
                if (!IsActive(runId) || cancellationToken.IsCancellationRequested) return;

                await _textInteractor.PasteAndSettleAsync(cancellationToken).ConfigureAwait(false);
            }
            catch (OperationCanceledException)
            {
                throw;
            }
            catch (Option1Exception ex)
            {
                if (IsActive(runId))
                {
                    await RestoreClipboardIfNeededAsync().ConfigureAwait(false);
                    await _hud.ShowErrorAsync(ex.HudMessage, CancellationToken.None).ConfigureAwait(false);
                }
                return;
            }

            if (!IsActive(runId) || cancellationToken.IsCancellationRequested) return;

            await RestoreClipboardIfNeededAsync().ConfigureAwait(false);
            if (IsActive(runId))
            {
                await _hud.HideAsync(CancellationToken.None).ConfigureAwait(false);
            }
        }
        catch (OperationCanceledException)
        {
            if (IsActive(runId))
            {
                await RestoreClipboardIfNeededAsync().ConfigureAwait(false);
                await _hud.HideAsync(CancellationToken.None).ConfigureAwait(false);
            }
        }
    }

    private bool IsActive(Guid runId)
    {
        lock (_gate)
        {
            return _activeRunId == runId;
        }
    }

    private async Task RestoreClipboardIfNeededAsync()
    {
        bool hasSnapshot;
        object? snapshot;
        lock (_gate)
        {
            hasSnapshot = _hasSavedOriginalClipboard;
            snapshot = _savedOriginalClipboard;
            _hasSavedOriginalClipboard = false;
            _savedOriginalClipboard = null;
        }

        if (hasSnapshot)
        {
            await _clipboard.RestoreAsync(snapshot, CancellationToken.None).ConfigureAwait(false);
        }
    }
}

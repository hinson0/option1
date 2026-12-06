using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Threading;
using Option1.App.Native;
using Option1.Core;

namespace Option1.App.Views;

public partial class TranslationResultWindow : Window, IResultCardPresenter
{
    private readonly IClipboardManager _clipboard;
    private readonly DispatcherTimer _copyResetTimer;

    private string _sourceText = "";
    private string _translatedText = "";
    private TranslationDirection _direction = TranslationDirection.Auto;
    private TranslationLanguage _nativeLanguage = TranslationLanguage.SimplifiedChinese;
    private TargetLanguageChoice _selectedTargetChoice = new TargetLanguageChoice.Preset(TranslationLanguage.English);
    private string _customTargetLanguage = "";
    private ActivePersonaSelection _selectedStyle = new ActivePersonaSelection.Preset(PersonaPreset.Colloquial);
    private bool _suppressSelectionEvent;
    private int _openDropDownCount;
    private CancellationTokenSource? _retranslateCts;
    private nint _previousForegroundHwnd;

    public Func<string, ActivePersonaSelection, TranslationDirection, TranslationLanguage, ResolvedTargetLanguage, CancellationToken, Task<(string Translated, double ElapsedSeconds, string ModelName)>>? RetranslateHandler { get; set; }

    public TranslationResultWindow(IClipboardManager clipboard)
    {
        _clipboard = clipboard;
        InitializeComponent();

        _copyResetTimer = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(1200) };
        _copyResetTimer.Tick += (_, _) =>
        {
            _copyResetTimer.Stop();
            SetCopiedVisual(false);
        };

        PopulateStyleItems();
    }

    public Task ShowResultAsync(TranslationCardPayload payload, CancellationToken cancellationToken = default) =>
        Dispatcher.InvokeAsync(() =>
        {
            CancelRetranslation();
            _copyResetTimer.Stop();

            var fg = Win32Interop.GetForegroundWindow();
            if (fg != 0)
            {
                _previousForegroundHwnd = fg;
            }

            _sourceText = payload.SourceText;
            _translatedText = payload.TranslatedText;
            _direction = payload.Direction;
            _nativeLanguage = payload.NativeLanguage;
            _selectedTargetChoice = payload.TargetLanguageChoice ?? new TargetLanguageChoice.Preset(TranslationLanguage.English);
            _customTargetLanguage = ResolvedTargetLanguage.SanitizeCustomName(payload.CustomTargetLanguage);

            CardTitleText.Text = payload.Presentation == TranslationPresentation.ResultCard ? "浮窗对照" : "只读译文";
            HotkeyBadgeText.Text = payload.HotkeyDisplay;
            TranslatedTextBox.Text = payload.TranslatedText;
            TranslatedTextBox.Visibility = Visibility.Visible;
            LoadingText.Visibility = Visibility.Collapsed;
            ErrorText.Visibility = Visibility.Collapsed;
            SourceExcerptText.Text = $"原文：{payload.SourceText.Replace('\r', ' ').Replace('\n', ' ')}";
            MetadataText.Text = $"{payload.ElapsedSeconds:F2}s · {payload.ModelName}";
            SetCopiedVisual(false);
            CopyButton.IsEnabled = !string.IsNullOrEmpty(payload.TranslatedText);

            PopulateTargetLanguageItems();
            SelectComboForMode(payload.Mode);
            PositionNearCursorAndShow();
        }).Task;

    public Task HideAsync(CancellationToken cancellationToken = default) =>
        Dispatcher.InvokeAsync(() => DismissInternal(restorePreviousFocus: true)).Task;

    private void PopulateStyleItems()
    {
        _suppressSelectionEvent = true;
        StyleSelector.Items.Clear();
        foreach (var preset in PersonaPresetExtensions.AllPresets)
        {
            StyleSelector.Items.Add(new ComboBoxItem
            {
                Content = preset.DisplayName(),
                Tag = new ActivePersonaSelection.Preset(preset)
            });
        }
        StyleSelector.Items.Add(new ComboBoxItem
        {
            Content = "自定义",
            Tag = ActivePersonaSelection.Custom.Instance
        });
        _suppressSelectionEvent = false;
    }

    private void PopulateTargetLanguageItems()
    {
        _suppressSelectionEvent = true;
        TargetLanguageSelector.Items.Clear();

        foreach (var language in TranslationLanguageExtensions.AllLanguages)
        {
            if (language == _nativeLanguage) continue;
            TargetLanguageSelector.Items.Add(new ComboBoxItem
            {
                Content = language.DisplayName(),
                Tag = new TargetLanguageChoice.Preset(language)
            });
        }

        if (_customTargetLanguage.Length > 0)
        {
            TargetLanguageSelector.Items.Add(new ComboBoxItem
            {
                Content = _customTargetLanguage,
                Tag = TargetLanguageChoice.Custom.Instance
            });
        }

        var resolved = ResolvedTargetLanguage.Resolve(_selectedTargetChoice, _customTargetLanguage, _nativeLanguage);
        var effectiveTag = resolved.Preset is { } preset
            ? new TargetLanguageChoice.Preset(preset)
            : resolved.Choice;
        foreach (ComboBoxItem item in TargetLanguageSelector.Items)
        {
            if (Equals(item.Tag, effectiveTag))
            {
                TargetLanguageSelector.SelectedItem = item;
                break;
            }
        }
        _suppressSelectionEvent = false;
    }

    private void SelectComboForMode(TranslationMode mode)
    {
        _suppressSelectionEvent = true;
        ActivePersonaSelection target = mode switch
        {
            TranslationMode.Colloquial => new ActivePersonaSelection.Preset(PersonaPreset.Colloquial),
            TranslationMode.Persona p => PersonaPresetExtensions.AllPresets
                .FirstOrDefault(x => x.DisplayName() == p.Label) is var match &&
                PersonaPresetExtensions.AllPresets.Any(x => x.DisplayName() == p.Label)
                ? new ActivePersonaSelection.Preset(match)
                : ActivePersonaSelection.Custom.Instance,
            _ => ActivePersonaSelection.Custom.Instance
        };
        _selectedStyle = target;

        foreach (ComboBoxItem item in StyleSelector.Items)
        {
            if (Equals(item.Tag, target))
            {
                StyleSelector.SelectedItem = item;
                break;
            }
        }
        _suppressSelectionEvent = false;
    }

    private void PositionNearCursorAndShow()
    {
        UpdateLayout();
        var (workArea, cursor, _) = Win32Interop.GetActiveMonitorGeometryDip();
        var height = Math.Clamp(ActualHeight > 0 ? ActualHeight : 230, 170, 420);
        var pt = WindowPlacement.ComputeResultCardPosition(workArea, cursor, 412, height);
        Left = pt.X - 10; // compensate outer shadow margin
        Top = pt.Y - 10;
        if (!IsVisible)
        {
            Show();
        }
        Activate();
    }

    private async void OnTargetLanguageSelectionChanged(object sender, SelectionChangedEventArgs e)
    {
        if (_suppressSelectionEvent || RetranslateHandler is null)
        {
            return;
        }
        if (TargetLanguageSelector.SelectedItem is not ComboBoxItem { Tag: TargetLanguageChoice choice })
        {
            return;
        }
        _selectedTargetChoice = choice;
        await RetranslateCurrentAsync();
    }

    private async void OnStyleSelectionChanged(object sender, SelectionChangedEventArgs e)
    {
        if (_suppressSelectionEvent || RetranslateHandler is null)
        {
            return;
        }
        if (StyleSelector.SelectedItem is not ComboBoxItem { Tag: ActivePersonaSelection selection })
        {
            return;
        }
        _selectedStyle = selection;
        await RetranslateCurrentAsync();
    }

    private async Task RetranslateCurrentAsync()
    {
        if (RetranslateHandler is null) return;

        CancelRetranslation();
        _retranslateCts = new CancellationTokenSource();
        var ct = _retranslateCts.Token;

        var resolvedTarget = ResolvedTargetLanguage.Resolve(_selectedTargetChoice, _customTargetLanguage, _nativeLanguage);
        var styleLabel = _selectedStyle switch
        {
            ActivePersonaSelection.Preset p => p.Value.DisplayName(),
            _ => "自定义"
        };

        LoadingText.Text = $"正在按「{resolvedTarget.DisplayName} · {styleLabel}」重新翻译…";
        LoadingText.Visibility = Visibility.Visible;
        ErrorText.Visibility = Visibility.Collapsed;
        TranslatedTextBox.Visibility = Visibility.Collapsed;
        CopyButton.IsEnabled = false;
        SetCopiedVisual(false);

        try
        {
            var (translated, elapsed, model) = await RetranslateHandler(_sourceText, _selectedStyle, _direction, _nativeLanguage, resolvedTarget, ct);
            if (ct.IsCancellationRequested) return;

            _translatedText = translated;
            TranslatedTextBox.Text = translated;
            MetadataText.Text = $"{elapsed:F2}s · {model}";
            LoadingText.Visibility = Visibility.Collapsed;
            TranslatedTextBox.Visibility = Visibility.Visible;
            CopyButton.IsEnabled = !string.IsNullOrEmpty(translated);
        }
        catch (OperationCanceledException)
        {
        }
        catch (Option1Exception ex)
        {
            if (ct.IsCancellationRequested) return;
            LoadingText.Visibility = Visibility.Collapsed;
            ErrorText.Text = ex.HudMessage;
            ErrorText.Visibility = Visibility.Visible;
        }
        catch (Exception ex)
        {
            if (ct.IsCancellationRequested) return;
            LoadingText.Visibility = Visibility.Collapsed;
            ErrorText.Text = ex.Message;
            ErrorText.Visibility = Visibility.Visible;
        }
    }

    private async void OnCopyClick(object sender, RoutedEventArgs e)
    {
        if (string.IsNullOrEmpty(_translatedText))
        {
            return;
        }
        try
        {
            await _clipboard.WriteStringAsync(_translatedText);
            ErrorText.Visibility = Visibility.Collapsed;
            SetCopiedVisual(true);
            _copyResetTimer.Stop();
            _copyResetTimer.Start();
        }
        catch (Option1Exception ex)
        {
            ErrorText.Text = ex.HudMessage;
            ErrorText.Visibility = Visibility.Visible;
        }
        catch (Exception ex)
        {
            ErrorText.Text = $"复制失败：{ex.Message}";
            ErrorText.Visibility = Visibility.Visible;
        }
    }

    private void SetCopiedVisual(bool copied)
    {
        if (copied)
        {
            CopyButton.Content = "✓ 已复制";
            CopyButton.SetResourceReference(BackgroundProperty, "StatusGreenFillBrush");
        }
        else
        {
            CopyButton.Content = "复制译文";
            CopyButton.SetResourceReference(BackgroundProperty, "AccentFillBrush");
        }
    }

    private void OnCloseButtonClick(object sender, RoutedEventArgs e) =>
        DismissInternal(restorePreviousFocus: true);

    private void OnWindowPreviewKeyDown(object sender, KeyEventArgs e)
    {
        if (e.Key == Key.Escape)
        {
            e.Handled = true;
            DismissInternal(restorePreviousFocus: true);
        }
    }

    private void OnHeaderDragMouseDown(object sender, MouseButtonEventArgs e)
    {
        if (e.LeftButton == MouseButtonState.Pressed)
        {
            try
            {
                DragMove();
            }
            catch (InvalidOperationException)
            {
            }
        }
    }

    private void OnSelectorDropDownOpened(object? sender, EventArgs e) => _openDropDownCount++;
    private void OnSelectorDropDownClosed(object? sender, EventArgs e) => _openDropDownCount = Math.Max(0, _openDropDownCount - 1);

    private void OnWindowDeactivated(object? sender, EventArgs e)
    {
        if (_openDropDownCount == 0 && IsVisible)
        {
            DismissInternal(restorePreviousFocus: false);
        }
    }

    private void CancelRetranslation()
    {
        var previous = _retranslateCts;
        _retranslateCts = null;
        if (previous is null) return;
        using (previous)
        {
            previous.Cancel();
        }
    }

    private void DismissInternal(bool restorePreviousFocus)
    {
        CancelRetranslation();
        _copyResetTimer.Stop();
        if (IsVisible)
        {
            Hide();
        }
        if (restorePreviousFocus && _previousForegroundHwnd != 0)
        {
            Win32Interop.SetForegroundWindow(_previousForegroundHwnd);
        }
        _previousForegroundHwnd = 0;
    }
}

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
    private bool _suppressSelectionEvent;
    private bool _isPersonaDropDownOpen;
    private CancellationTokenSource? _retranslateCts;
    private nint _previousForegroundHwnd;

    public Func<string, ActivePersonaSelection, TranslationDirection, CancellationToken, Task<(string Translated, double ElapsedSeconds, string ModelName)>>? RetranslateHandler { get; set; }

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

        PopulatePersonaItems();
    }

    public Task ShowResultAsync(TranslationCardPayload payload, CancellationToken cancellationToken = default) =>
        Dispatcher.InvokeAsync(() =>
        {
            _retranslateCts?.Cancel();
            _copyResetTimer.Stop();

            var fg = Win32Interop.GetForegroundWindow();
            if (fg != 0)
            {
                _previousForegroundHwnd = fg;
            }

            _sourceText = payload.SourceText;
            _translatedText = payload.TranslatedText;
            _direction = payload.Direction;

            CardTitleText.Text = payload.Presentation == TranslationPresentation.ResultCard ? "浮窗对照译文" : "只读选区译文";
            HotkeyBadgeText.Text = payload.HotkeyDisplay;
            TranslatedTextBox.Text = payload.TranslatedText;
            TranslatedTextBox.Visibility = Visibility.Visible;
            LoadingText.Visibility = Visibility.Collapsed;
            ErrorText.Visibility = Visibility.Collapsed;
            SourceExcerptText.Text = $"原文：{payload.SourceText.Replace('\r', ' ').Replace('\n', ' ')}";
            MetadataText.Text = $"{payload.ElapsedSeconds:F2}s · {payload.ModelName}";
            SetCopiedVisual(false);
            CopyButton.IsEnabled = !string.IsNullOrEmpty(payload.TranslatedText);

            SelectComboForMode(payload.Mode);
            PositionNearCursorAndShow();
        }).Task;

    public Task HideAsync(CancellationToken cancellationToken = default) =>
        Dispatcher.InvokeAsync(() => DismissInternal(restorePreviousFocus: true)).Task;

    private void PopulatePersonaItems()
    {
        _suppressSelectionEvent = true;
        PersonaSelector.Items.Clear();
        foreach (var preset in PersonaPresetExtensions.AllPresets)
        {
            PersonaSelector.Items.Add(new ComboBoxItem
            {
                Content = preset.DisplayName(),
                Tag = new ActivePersonaSelection.Preset(preset)
            });
        }
        PersonaSelector.Items.Add(new ComboBoxItem
        {
            Content = "自定义",
            Tag = ActivePersonaSelection.Custom.Instance
        });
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

        foreach (ComboBoxItem item in PersonaSelector.Items)
        {
            if (Equals(item.Tag, target))
            {
                PersonaSelector.SelectedItem = item;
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

    private async void OnPersonaSelectionChanged(object sender, SelectionChangedEventArgs e)
    {
        if (_suppressSelectionEvent || RetranslateHandler is null)
        {
            return;
        }
        if (PersonaSelector.SelectedItem is not ComboBoxItem item || item.Tag is not ActivePersonaSelection selection)
        {
            return;
        }

        _retranslateCts?.Cancel();
        _retranslateCts = new CancellationTokenSource();
        var ct = _retranslateCts.Token;

        LoadingText.Text = $"正在按「{item.Content}」重新翻译…";
        LoadingText.Visibility = Visibility.Visible;
        ErrorText.Visibility = Visibility.Collapsed;
        TranslatedTextBox.Visibility = Visibility.Collapsed;
        CopyButton.IsEnabled = false;
        SetCopiedVisual(false);

        try
        {
            var (translated, elapsed, model) = await RetranslateHandler(_sourceText, selection, _direction, ct);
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
            LoadingText.Visibility = Visibility.Collapsed;
            ErrorText.Text = ex.HudMessage;
            ErrorText.Visibility = Visibility.Visible;
        }
        catch (Exception ex)
        {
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

    private void OnPersonaDropDownOpened(object? sender, EventArgs e) => _isPersonaDropDownOpen = true;
    private void OnPersonaDropDownClosed(object? sender, EventArgs e) => _isPersonaDropDownOpen = false;

    private void OnWindowDeactivated(object? sender, EventArgs e)
    {
        if (!_isPersonaDropDownOpen && IsVisible)
        {
            DismissInternal(restorePreviousFocus: false);
        }
    }

    private void DismissInternal(bool restorePreviousFocus)
    {
        _retranslateCts?.Cancel();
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

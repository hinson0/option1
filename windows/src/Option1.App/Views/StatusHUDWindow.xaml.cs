using System.Windows;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Media.Animation;
using System.Windows.Threading;
using Option1.App.Native;
using Option1.Core;

namespace Option1.App.Views;

public partial class StatusHUDWindow : Window, IHudPresenter
{
    private readonly DispatcherTimer _autoHideTimer;
    private readonly Storyboard _waveformStoryboard;
    private bool _animating;

    public HudPosition PositionMode { get; set; } = HudPosition.BottomCenter;
    public event Action<bool>? BusyStateChanged;

    public StatusHUDWindow()
    {
        InitializeComponent();

        _autoHideTimer = new DispatcherTimer
        {
            Interval = TimeSpan.FromMilliseconds(2200)
        };
        _autoHideTimer.Tick += (_, _) =>
        {
            _autoHideTimer.Stop();
            DismissInternal();
        };

        _waveformStoryboard = BuildWaveformStoryboard();
        SourceInitialized += (_, _) =>
        {
            var hwnd = new WindowInteropHelper(this).Handle;
            Win32Interop.ApplyNonActivatingExStyle(hwnd, clickThrough: true);
        };
    }

    public Task ShowTranslatingAsync(string label, CancellationToken cancellationToken = default) =>
        Dispatcher.InvokeAsync(() =>
        {
            _autoHideTimer.Stop();
            BusyStateChanged?.Invoke(true);
            WaveformPanel.Visibility = Visibility.Visible;
            WarningGlyph.Visibility = Visibility.Collapsed;
            MessageText.Text = $"翻译中 · {label}";
            StartWaveform();
            PositionAndShow();
        }).Task;

    public Task ShowErrorAsync(string message, CancellationToken cancellationToken = default) =>
        Dispatcher.InvokeAsync(() =>
        {
            _autoHideTimer.Stop();
            BusyStateChanged?.Invoke(false);
            StopWaveform();
            WaveformPanel.Visibility = Visibility.Collapsed;
            WarningGlyph.Visibility = Visibility.Visible;
            MessageText.Text = message;
            PositionAndShow();
            _autoHideTimer.Start();
        }).Task;

    public Task HideAsync(CancellationToken cancellationToken = default) =>
        Dispatcher.InvokeAsync(() =>
        {
            _autoHideTimer.Stop();
            BusyStateChanged?.Invoke(false);
            DismissInternal();
        }).Task;

    private void DismissInternal()
    {
        StopWaveform();
        if (IsVisible)
        {
            Hide();
        }
    }

    private void PositionAndShow()
    {
        UpdateLayout();
        var width = Math.Clamp(ActualWidth > 0 ? ActualWidth : DesiredSize.Width, 136, 440);
        var height = Math.Max(ActualHeight > 0 ? ActualHeight : DesiredSize.Height, 36);
        var (workArea, cursor, _) = Win32Interop.GetActiveMonitorGeometryDip();
        var pt = WindowPlacement.ComputeHudPosition(PositionMode, workArea, cursor, width, height);
        Left = pt.X;
        Top = pt.Y;
        if (!IsVisible)
        {
            Show();
        }
    }

    private void StartWaveform()
    {
        if (!SystemParameters.ClientAreaAnimation || _animating)
        {
            return;
        }
        _animating = true;
        _waveformStoryboard.Begin(this, isControllable: true);
    }

    private void StopWaveform()
    {
        if (!_animating) return;
        _animating = false;
        _waveformStoryboard.Stop(this);
    }

    private Storyboard BuildWaveformStoryboard()
    {
        var sb = new Storyboard { RepeatBehavior = RepeatBehavior.Forever };
        ScaleTransform[] scales = [Scale0, Scale1, Scale2, Scale3, Scale4];
        for (var i = 0; i < scales.Length; i++)
        {
            var anim = new DoubleAnimation
            {
                From = 0.48,
                To = 1.25,
                Duration = TimeSpan.FromMilliseconds(420),
                AutoReverse = true,
                BeginTime = TimeSpan.FromMilliseconds(i * 80),
                EasingFunction = new SineEase { EasingMode = EasingMode.EaseInOut }
            };
            Storyboard.SetTarget(anim, scales[i]);
            Storyboard.SetTargetProperty(anim, new PropertyPath(ScaleTransform.ScaleYProperty));
            sb.Children.Add(anim);
        }
        return sb;
    }
}

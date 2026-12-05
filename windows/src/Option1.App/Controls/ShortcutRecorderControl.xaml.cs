using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using Option1.Core;

namespace Option1.App.Controls;

public partial class ShortcutRecorderControl : UserControl
{
    public static readonly DependencyProperty BindingProperty =
        DependencyProperty.Register(
            nameof(Binding),
            typeof(HotkeyBinding),
            typeof(ShortcutRecorderControl),
            new PropertyMetadata(HotkeyBinding.DefaultColloquial, OnBindingPropertyChanged));

    public static readonly DependencyProperty DefaultBindingProperty =
        DependencyProperty.Register(
            nameof(DefaultBinding),
            typeof(HotkeyBinding),
            typeof(ShortcutRecorderControl),
            new PropertyMetadata(HotkeyBinding.DefaultColloquial, OnBindingPropertyChanged));

    private bool _isRecording;

    public HotkeyBinding Binding
    {
        get => (HotkeyBinding)GetValue(BindingProperty);
        set => SetValue(BindingProperty, value);
    }

    public HotkeyBinding DefaultBinding
    {
        get => (HotkeyBinding)GetValue(DefaultBindingProperty);
        set => SetValue(DefaultBindingProperty, value);
    }

    public event Action? RecordingStarted;
    public event Action? RecordingEnded;
    public event Action<HotkeyBinding>? HotkeyCommitted;
    public event Action? ResetRequested;

    public ShortcutRecorderControl()
    {
        InitializeComponent();
        RefreshDisplay();
    }

    private static void OnBindingPropertyChanged(DependencyObject d, DependencyPropertyChangedEventArgs e)
    {
        if (d is ShortcutRecorderControl ctrl)
        {
            ctrl.RefreshDisplay();
        }
    }

    private void OnCapsuleMouseLeftButtonDown(object sender, MouseButtonEventArgs e)
    {
        if (e.OriginalSource == ResetButton)
        {
            return;
        }
        e.Handled = true;
        EnterRecording();
    }

    private void OnResetClick(object sender, RoutedEventArgs e)
    {
        e.Handled = true;
        ExitRecording();
        ResetRequested?.Invoke();
    }

    private void OnControlLostFocus(object sender, KeyboardFocusChangedEventArgs e)
    {
        ExitRecording();
    }

    private void OnControlPreviewKeyDown(object sender, KeyEventArgs e)
    {
        if (!_isRecording)
        {
            return;
        }
        e.Handled = true;

        var key = e.Key == Key.System ? e.SystemKey : e.Key;
        if (key == Key.Escape)
        {
            ExitRecording();
            return;
        }

        if (IsModifierKey(key))
        {
            return;
        }

        var modifiers = HotkeyModifiers.None;
        var kbMods = Keyboard.Modifiers;
        if (kbMods.HasFlag(ModifierKeys.Control)) modifiers |= HotkeyModifiers.Control;
        if (kbMods.HasFlag(ModifierKeys.Alt)) modifiers |= HotkeyModifiers.Alt;
        if (kbMods.HasFlag(ModifierKeys.Shift)) modifiers |= HotkeyModifiers.Shift;
        if (kbMods.HasFlag(ModifierKeys.Windows)) modifiers |= HotkeyModifiers.Win;

        var vk = (uint)KeyInterop.VirtualKeyFromKey(key);
        if (vk == 0)
        {
            return;
        }

        var candidate = new HotkeyBinding(vk, modifiers);
        ExitRecording();
        HotkeyCommitted?.Invoke(candidate);
    }

    private void EnterRecording()
    {
        if (_isRecording) return;
        _isRecording = true;
        Focus();
        Keyboard.Focus(this);
        RecordingStarted?.Invoke();
        RefreshDisplay();
    }

    private void ExitRecording()
    {
        if (!_isRecording) return;
        _isRecording = false;
        RecordingEnded?.Invoke();
        RefreshDisplay();
    }

    private void RefreshDisplay()
    {
        if (_isRecording)
        {
            BindingText.Text = "请按组合键… (Esc 取消)";
            BindingText.SetResourceReference(TextBlock.ForegroundProperty, "AccentInkBrush");
            CapsuleBorder.SetResourceReference(Border.BackgroundProperty, "AccentSoftBrush");
            CapsuleBorder.SetResourceReference(Border.BorderBrushProperty, "AccentFillBrush");
            ResetButton.Visibility = Visibility.Collapsed;
        }
        else
        {
            BindingText.Text = Binding?.DisplayString ?? "";
            BindingText.SetResourceReference(TextBlock.ForegroundProperty, "TextPrimaryBrush");
            CapsuleBorder.SetResourceReference(Border.BackgroundProperty, "ControlRecessBrush");
            CapsuleBorder.SetResourceReference(Border.BorderBrushProperty, "BorderBrushSubtle");
            ResetButton.Visibility = Visibility.Visible;
            ResetButton.IsEnabled = Binding != DefaultBinding;
            ResetButton.Opacity = ResetButton.IsEnabled ? 1.0 : 0.35;
        }
    }

    private static bool IsModifierKey(Key key) => key is
        Key.LeftCtrl or Key.RightCtrl or
        Key.LeftAlt or Key.RightAlt or
        Key.LeftShift or Key.RightShift or
        Key.LWin or Key.RWin;
}

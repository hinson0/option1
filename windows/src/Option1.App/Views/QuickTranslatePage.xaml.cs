using System.ComponentModel;
using System.Windows;
using System.Windows.Controls;
using Option1.App.ViewModels;
using Option1.Core;

namespace Option1.App.Views;

public partial class QuickTranslatePage : UserControl
{
    private MainViewModel? _vm;
    private bool _syncing;

    public QuickTranslatePage()
    {
        InitializeComponent();

        DirectionCombo.Items.Add(new ComboBoxItem { Content = TranslationDirection.Auto.DisplayName(), Tag = TranslationDirection.Auto });
        DirectionCombo.Items.Add(new ComboBoxItem { Content = TranslationDirection.ToEnglish.DisplayName(), Tag = TranslationDirection.ToEnglish });

        ColloquialRecorder.DefaultBinding = HotkeyBinding.DefaultColloquial;
        PersonaRecorder.DefaultBinding = HotkeyBinding.DefaultPersona;
        PopupRecorder.DefaultBinding = HotkeyBinding.DefaultPopup;

        ColloquialRecorder.RecordingStarted += () => _vm?.SuspendHotkeys();
        ColloquialRecorder.RecordingEnded += () => _vm?.ResumeHotkeys();
        ColloquialRecorder.HotkeyCommitted += binding => _vm?.CommitColloquialHotkey(binding);
        ColloquialRecorder.ResetRequested += () => _vm?.ResetColloquialHotkey();

        PersonaRecorder.RecordingStarted += () => _vm?.SuspendHotkeys();
        PersonaRecorder.RecordingEnded += () => _vm?.ResumeHotkeys();
        PersonaRecorder.HotkeyCommitted += binding => _vm?.CommitPersonaHotkey(binding);
        PersonaRecorder.ResetRequested += () => _vm?.ResetPersonaHotkey();

        PopupRecorder.RecordingStarted += () => _vm?.SuspendHotkeys();
        PopupRecorder.RecordingEnded += () => _vm?.ResumeHotkeys();
        PopupRecorder.HotkeyCommitted += binding => _vm?.CommitPopupHotkey(binding);
        PopupRecorder.ResetRequested += () => _vm?.ResetPopupHotkey();
    }

    internal void Bind(MainViewModel vm)
    {
        if (_vm is not null)
        {
            _vm.PropertyChanged -= OnVmPropertyChanged;
        }
        _vm = vm;
        _vm.PropertyChanged += OnVmPropertyChanged;
        Refresh();
    }

    private void OnVmPropertyChanged(object? sender, PropertyChangedEventArgs e) => Refresh();

    private void Refresh()
    {
        if (_vm is null) return;
        _syncing = true;

        ColloquialRecorder.Binding = _vm.ColloquialBinding;
        PersonaRecorder.Binding = _vm.PersonaBinding;
        PopupRecorder.Binding = _vm.PopupBinding;
        EditableDemoTitle.Text = $"输入框按 {_vm.ColloquialBinding.CompactDisplayString} / {_vm.PersonaBinding.CompactDisplayString}";
        PopupDemoTitle.Text = $"浮窗对照按 {_vm.PopupBinding.CompactDisplayString}";
        PersonaRowTitle.Text = $"风格预设快捷键（当前：{_vm.ActivePersonaDisplayName}）";
        ReadOnlyCardSubtitle.Text = $"仅控制 {_vm.ColloquialBinding.CompactDisplayString} / {_vm.PersonaBinding.CompactDisplayString} 在网页、PDF 等只读区域的自动弹卡。{_vm.PopupBinding.CompactDisplayString} 独立触发浮窗对照。";
        ReadOnlyCardToggle.IsChecked = _vm.ShowCardOnReadOnly;

        foreach (ComboBoxItem item in DirectionCombo.Items)
        {
            if (item.Tag is TranslationDirection d && d == _vm.Direction)
            {
                DirectionCombo.SelectedItem = item;
                break;
            }
        }

        if (_vm.HasHotkeyError)
        {
            HotkeyErrorText.Text = _vm.HotkeyError ?? "";
            HotkeyErrorBanner.Visibility = Visibility.Visible;
        }
        else
        {
            HotkeyErrorBanner.Visibility = Visibility.Collapsed;
        }

        _syncing = false;
    }

    private void OnDirectionChanged(object sender, SelectionChangedEventArgs e)
    {
        if (_syncing || _vm is null) return;
        if (DirectionCombo.SelectedItem is ComboBoxItem { Tag: TranslationDirection dir })
        {
            _vm.Direction = dir;
        }
    }

    private void OnReadOnlyToggleClick(object sender, RoutedEventArgs e)
    {
        if (_syncing || _vm is null) return;
        _vm.ShowCardOnReadOnly = ReadOnlyCardToggle.IsChecked == true;
    }
}

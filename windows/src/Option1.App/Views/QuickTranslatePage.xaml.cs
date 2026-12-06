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

        var styles = new List<KeyValuePair<ActivePersonaSelection, string>>();
        foreach (var preset in PersonaPresetExtensions.AllPresets)
        {
            styles.Add(new(new ActivePersonaSelection.Preset(preset), preset.DisplayName()));
        }
        styles.Add(new(ActivePersonaSelection.Custom.Instance, "自定义"));
        InPlaceStyleCombo.ItemsSource = styles;
        PopupStyleCombo.ItemsSource = styles;

        InPlaceRecorder.DefaultBinding = HotkeyBinding.DefaultInPlace;
        PopupRecorder.DefaultBinding = HotkeyBinding.DefaultPopup;

        InPlaceRecorder.RecordingStarted += () => _vm?.SuspendHotkeys();
        InPlaceRecorder.RecordingEnded += () => _vm?.ResumeHotkeys();
        InPlaceRecorder.HotkeyCommitted += binding => _vm?.CommitInPlaceHotkey(binding);
        InPlaceRecorder.ResetRequested += () => _vm?.ResetInPlaceHotkey();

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
        DataContext = vm;
        _vm.PropertyChanged += OnVmPropertyChanged;
        Refresh();
    }

    private void OnVmPropertyChanged(object? sender, PropertyChangedEventArgs e) => Refresh();

    private void Refresh()
    {
        if (_vm is null) return;
        _syncing = true;

        InPlaceRecorder.Binding = _vm.InPlaceBinding;
        PopupRecorder.Binding = _vm.PopupBinding;
        EditableDemoTitle.Text = $"原地翻译按 {_vm.InPlaceBinding.CompactDisplayString}";
        PopupDemoTitle.Text = $"浮窗对照按 {_vm.PopupBinding.CompactDisplayString}";
        InPlaceStyleSubtitle.Text = $"按 {_vm.InPlaceBinding.CompactDisplayString} 翻译时生效（默认口语化）。";
        PopupStyleSubtitle.Text = $"按 {_vm.PopupBinding.CompactDisplayString} 浮窗对照时生效（默认书面）。";
        ReadOnlyCardSubtitle.Text = $"仅控制 {_vm.InPlaceBinding.CompactDisplayString} 在网页、PDF 等只读区域的自动弹卡。{_vm.PopupBinding.CompactDisplayString} 始终触发浮窗对照。";
        ReadOnlyCardToggle.IsChecked = _vm.ShowCardOnReadOnly;

        var translation = _vm.Config.Translation;
        var pairText = translation.Direction == TranslationDirection.Auto
            ? $"{translation.NativeLanguage.DisplayName()} ↔ {translation.ResolvedTargetLanguage.DisplayName}"
            : $"任意语言 → {translation.ResolvedTargetLanguage.DisplayName}";
        CurrentLanguageSummaryText.Text =
            $"当前翻译语言：{pairText}（{_vm.InPlaceBinding.CompactDisplayString} 与 {_vm.PopupBinding.CompactDisplayString} 共用）";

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

    private void OnOpenLanguagesTabClick(object sender, RoutedEventArgs e)
    {
        if (_vm is not null)
        {
            _vm.SelectedTab = SettingsTab.Languages;
        }
    }

    private void OnReadOnlyToggleClick(object sender, RoutedEventArgs e)
    {
        if (_syncing || _vm is null) return;
        _vm.ShowCardOnReadOnly = ReadOnlyCardToggle.IsChecked == true;
    }
}

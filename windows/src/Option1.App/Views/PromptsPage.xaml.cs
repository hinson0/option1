using System.ComponentModel;
using System.Windows;
using System.Windows.Controls;
using Option1.App.ViewModels;
using Option1.Core;

namespace Option1.App.Views;

public partial class PromptsPage : UserControl
{
    private MainViewModel? _vm;
    private bool _syncing;
    private readonly List<(Button Button, ActivePersonaSelection Selection, TextBlock Caption, string Label)> _tiles = [];

    public PromptsPage()
    {
        InitializeComponent();
        BuildStyleTiles();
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

    private void BuildStyleTiles()
    {
        StyleGrid.Children.Clear();
        _tiles.Clear();

        foreach (var preset in PersonaPresetExtensions.AllPresets)
        {
            AddTile(new ActivePersonaSelection.Preset(preset), preset.DisplayName());
        }
        AddTile(ActivePersonaSelection.Custom.Instance, "自定义");
    }

    private void AddTile(ActivePersonaSelection selection, string label)
    {
        var caption = new TextBlock
        {
            TextAlignment = TextAlignment.Center,
            TextWrapping = TextWrapping.Wrap
        };
        var btn = new Button
        {
            Content = caption,
            Margin = new Thickness(0, 0, 8, 8),
            MinHeight = 48,
            FontSize = 13,
            FontWeight = FontWeights.Medium,
            Style = (Style)Application.Current.FindResource("Option1SecondaryButton")
        };
        btn.Click += (_, _) =>
        {
            if (_vm is not null)
            {
                _vm.EditingSelection = selection;
            }
        };
        _tiles.Add((btn, selection, caption, label));
        StyleGrid.Children.Add(btn);
    }

    private void OnVmPropertyChanged(object? sender, PropertyChangedEventArgs e) => Refresh();

    private void Refresh()
    {
        if (_vm is null) return;
        _syncing = true;

        StyleAssignmentHint.Text = $"点选切换编辑；在「快捷翻译」为 {_vm.InPlaceBinding.CompactDisplayString} / {_vm.PopupBinding.CompactDisplayString} 指定风格";
        EditorTitleText.Text = $"{_vm.EditingStyleDisplayName} · 提示词指令";

        if (PromptEditorBox.Text != _vm.EditingPromptText)
        {
            PromptEditorBox.Text = _vm.EditingPromptText;
        }

        ResetPromptButton.Content = _vm.EditingSelection is ActivePersonaSelection.Custom ? "清空" : "恢复默认";
        ResetPromptButton.IsEnabled = _vm.CanResetEditingPrompt;

        foreach (var (btn, sel, caption, label) in _tiles)
        {
            var keys = new List<string>(2);
            if (sel == _vm.InPlaceSelection) keys.Add(_vm.InPlaceBinding.CompactDisplayString);
            if (sel == _vm.PopupSelection) keys.Add(_vm.PopupBinding.CompactDisplayString);
            caption.Text = keys.Count == 0 ? label : $"{label}\n{string.Join(" / ", keys)}";
            var isSelected = Equals(sel, _vm.EditingSelection);
            btn.Style = (Style)Application.Current.FindResource(
                isSelected ? "Option1PrimaryButton" : "Option1SecondaryButton");
        }

        _syncing = false;
    }

    private void OnPromptTextChanged(object sender, TextChangedEventArgs e)
    {
        if (_syncing || _vm is null) return;
        _vm.EditingPromptText = PromptEditorBox.Text;
    }

    private void OnResetPromptClick(object sender, RoutedEventArgs e)
    {
        _vm?.ResetEditingPrompt();
    }
}

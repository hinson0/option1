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
    private readonly List<(Button Button, ActivePersonaSelection Selection, string Label)> _tiles = [];

    public PromptsPage()
    {
        InitializeComponent();
        BuildPersonaTiles();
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

    private void BuildPersonaTiles()
    {
        PersonaGrid.Children.Clear();
        _tiles.Clear();

        foreach (var preset in PersonaPresetExtensions.AllPresets)
        {
            AddTile(new ActivePersonaSelection.Preset(preset), preset.DisplayName());
        }
        AddTile(ActivePersonaSelection.Custom.Instance, "自定义");
    }

    private void AddTile(ActivePersonaSelection selection, string label)
    {
        var btn = new Button
        {
            Content = label,
            Margin = new Thickness(0, 0, 8, 8),
            Height = 40,
            FontSize = 13,
            FontWeight = FontWeights.Medium,
            Style = (Style)Application.Current.FindResource("Option1SecondaryButton")
        };
        btn.Click += (_, _) =>
        {
            if (_vm is not null)
            {
                _vm.PersonaSelection = selection;
            }
        };
        _tiles.Add((btn, selection, label));
        PersonaGrid.Children.Add(btn);
    }

    private void OnVmPropertyChanged(object? sender, PropertyChangedEventArgs e) => Refresh();

    private void Refresh()
    {
        if (_vm is null) return;
        _syncing = true;

        ActiveBadgeText.Text = $"{_vm.PersonaBinding.CompactDisplayString} / {_vm.PopupBinding.CompactDisplayString} 生效中";
        EditorTitleText.Text = $"{_vm.ActivePersonaDisplayName} · 提示词指令";

        if (PromptEditorBox.Text != _vm.ActivePromptText)
        {
            PromptEditorBox.Text = _vm.ActivePromptText;
        }

        ResetPromptButton.Content = _vm.PersonaSelection is ActivePersonaSelection.Custom ? "清空" : "恢复默认";
        ResetPromptButton.IsEnabled = _vm.CanResetActivePrompt;

        foreach (var (btn, sel, _) in _tiles)
        {
            var isSelected = Equals(sel, _vm.PersonaSelection);
            btn.Style = (Style)Application.Current.FindResource(
                isSelected ? "Option1PrimaryButton" : "Option1SecondaryButton");
        }

        _syncing = false;
    }

    private void OnPromptTextChanged(object sender, TextChangedEventArgs e)
    {
        if (_syncing || _vm is null) return;
        _vm.ActivePromptText = PromptEditorBox.Text;
    }

    private void OnResetPromptClick(object sender, RoutedEventArgs e)
    {
        _vm?.ResetActivePrompt();
    }
}

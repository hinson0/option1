using System.ComponentModel;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using Option1.App.ViewModels;
using Option1.Core;

namespace Option1.App.Views;

public partial class LanguagesPage : UserControl
{
    private MainViewModel? _vm;
    private bool _syncing;
    private bool _refreshPending;
    private TranslationLanguage? _tileNativeLanguage;

    public LanguagesPage()
    {
        InitializeComponent();

        foreach (var language in TranslationLanguageExtensions.AllLanguages)
        {
            NativeLanguageCombo.Items.Add(new ComboBoxItem
            {
                Content = language.DisplayName(),
                Tag = language
            });
        }

        DirectionCombo.Items.Add(new ComboBoxItem
        {
            Content = TranslationDirection.Auto.DisplayName(),
            Tag = TranslationDirection.Auto
        });
        DirectionCombo.Items.Add(new ComboBoxItem
        {
            Content = TranslationDirection.ToTarget.DisplayName(),
            Tag = TranslationDirection.ToTarget
        });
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

    public void FocusCustomInput()
    {
        if (CustomLanguagePanel.Visibility == Visibility.Visible)
        {
            CustomLanguageTextBox.Focus();
            CustomLanguageTextBox.CaretIndex = CustomLanguageTextBox.Text.Length;
        }
    }

    private void OnVmPropertyChanged(object? sender, PropertyChangedEventArgs e)
    {
        if (_refreshPending) return;
        if (string.IsNullOrEmpty(e.PropertyName) || e.PropertyName is
            nameof(MainViewModel.ResolvedTargetLanguage) or nameof(MainViewModel.Direction) or
            nameof(MainViewModel.InPlaceBinding) or nameof(MainViewModel.PopupBinding))
        {
            _refreshPending = true;
            Dispatcher.InvokeAsync(() =>
            {
                _refreshPending = false;
                Refresh();
            });
        }
    }

    private void Refresh()
    {
        if (_vm is null) return;
        _syncing = true;

        var translation = _vm.Config.Translation;
        var resolved = translation.ResolvedTargetLanguage;
        var nativeName = translation.NativeLanguage.DisplayName();

        LanguagePairHeaderText.Text = translation.Direction == TranslationDirection.Auto
            ? $"{nativeName} ↔ {resolved.DisplayName}"
            : $"任意语言 → {resolved.DisplayName}";

        TargetLanguageIntroText.Text =
            $"快捷键 {_vm.InPlaceBinding.CompactDisplayString} 与 {_vm.PopupBinding.CompactDisplayString} 共用当前目标语言；可在托盘菜单一键切换，浮窗对照内支持临时切换重译。";

        if (_tileNativeLanguage != translation.NativeLanguage)
        {
            RebuildLanguageTiles(translation);
            _tileNativeLanguage = translation.NativeLanguage;
        }
        foreach (LanguageTile tile in LanguageTileGrid.Children)
        {
            tile.UpdateSelection(translation);
        }

        var isCustomSelected = translation.EffectiveTargetChoice is TargetLanguageChoice.Custom;
        CustomLanguagePanel.Visibility = isCustomSelected ? Visibility.Visible : Visibility.Collapsed;
        if (!CustomLanguageTextBox.IsKeyboardFocusWithin && CustomLanguageTextBox.Text != translation.CustomTargetLanguage)
        {
            CustomLanguageTextBox.Text = translation.CustomTargetLanguage;
        }
        if (resolved.IsCustomFallback)
        {
            CustomLanguageHintText.Text = $"请填写语言或方言名称；留空时将自动回退为{resolved.DisplayName}。";
            CustomLanguageHintText.SetResourceReference(TextBlock.ForegroundProperty, "StatusAmberBrush");
        }
        else
        {
            CustomLanguageHintText.Text = $"已生效：将按「{resolved.DisplayName}」进行翻译（如泰语、四川话、文言文）。";
            CustomLanguageHintText.SetResourceReference(TextBlock.ForegroundProperty, "TextSecondaryBrush");
        }

        foreach (ComboBoxItem item in NativeLanguageCombo.Items)
        {
            if (item.Tag is TranslationLanguage lang && lang == translation.NativeLanguage)
            {
                NativeLanguageCombo.SelectedItem = item;
                break;
            }
        }

        foreach (ComboBoxItem item in DirectionCombo.Items)
        {
            if (item.Tag is TranslationDirection dir && dir == translation.Direction)
            {
                DirectionCombo.SelectedItem = item;
                break;
            }
        }

        if (translation.Direction == TranslationDirection.Auto)
        {
            DirectionSubtitleText.Text = resolved.IsCantonese && translation.NativeLanguage.IsChineseStandard()
                ? $"输入普通话/书面中文译为地道粤语白话；输入粤语或其他外语自动译回{nativeName}。"
                : $"输入{nativeName}译为{resolved.DisplayName}；输入{resolved.DisplayName}或其他外语自动译回{nativeName}。";
        }
        else
        {
            DirectionSubtitleText.Text = $"无论输入何种语言，始终直接译为{resolved.DisplayName}。";
        }

        _syncing = false;
    }

    private void RebuildLanguageTiles(TranslationBehaviorConfig translation)
    {
        LanguageTileGrid.Children.Clear();
        foreach (var language in translation.AvailableTargetLanguages)
        {
            AddTile(new TargetLanguageChoice.Preset(language), language.DisplayName(), language.ShortLabel());
        }
        AddTile(TargetLanguageChoice.Custom.Instance, "自定义", "＋");
    }

    private void AddTile(TargetLanguageChoice choice, string title, string shortTag)
    {
        var tile = new LanguageTile(choice, title, shortTag);
        tile.Click += (_, _) =>
        {
            if (_vm is null) return;
            _vm.TargetLanguage = choice;
            if (choice is TargetLanguageChoice.Custom) Dispatcher.BeginInvoke(FocusCustomInput);
        };
        LanguageTileGrid.Children.Add(tile);
    }

    private sealed class LanguageTile : Button
    {
        private readonly TargetLanguageChoice _choice;
        private readonly Border _border;
        private readonly TextBlock _title;
        private readonly TextBlock _shortLabel;

        public LanguageTile(TargetLanguageChoice choice, string title, string shortTag)
        {
            _choice = choice;
            _title = new TextBlock
            {
                Text = title,
                FontSize = 12.5,
                HorizontalAlignment = HorizontalAlignment.Center,
                TextTrimming = TextTrimming.CharacterEllipsis
            };
            _shortLabel = new TextBlock
            {
                Text = shortTag,
                FontFamily = new FontFamily("Consolas, Microsoft YaHei UI"),
                FontSize = 10.5,
                HorizontalAlignment = HorizontalAlignment.Center,
                Margin = new Thickness(0, 2, 0, 0)
            };
            var stack = new StackPanel
            {
                HorizontalAlignment = HorizontalAlignment.Center,
                VerticalAlignment = VerticalAlignment.Center
            };
            stack.Children.Add(_title);
            stack.Children.Add(_shortLabel);

            _border = new Border
            {
                CornerRadius = new CornerRadius(9),
                BorderThickness = new Thickness(1),
                Padding = new Thickness(6, 7, 6, 7),
                Child = stack
            };
            Content = _border;
            Margin = new Thickness(0, 0, 8, 8);
            Padding = new Thickness(0);
            BorderThickness = new Thickness(0);
            Background = Brushes.Transparent;
            Cursor = System.Windows.Input.Cursors.Hand;
            System.Windows.Automation.AutomationProperties.SetName(this, title);
        }

        public void UpdateSelection(TranslationBehaviorConfig translation)
        {
            var selected = Equals(_choice, translation.EffectiveTargetChoice);
            _title.FontWeight = selected ? FontWeights.SemiBold : FontWeights.Medium;
            _title.SetResourceReference(TextBlock.ForegroundProperty, selected ? "AccentInkBrush" : "TextPrimaryBrush");
            _shortLabel.SetResourceReference(TextBlock.ForegroundProperty, selected ? "AccentInkBrush" : "TextTertiaryBrush");
            _border.SetResourceReference(Border.BackgroundProperty, selected ? "AccentSoftBrush" : "ControlRecessBrush");
            _border.SetResourceReference(Border.BorderBrushProperty, selected ? "AccentFillBrush" : "BorderBrushSubtle");
            if (_choice is TargetLanguageChoice.Custom)
            {
                _shortLabel.Text = translation.HasNonEmptyCustomTargetLanguage
                    ? ResolvedTargetLanguage.MakeCustomShortLabel(translation.CustomTargetLanguage)
                    : "＋";
            }
        }
    }

    private void OnCustomLanguageTextChanged(object sender, TextChangedEventArgs e)
    {
        if (_syncing || _vm is null) return;
        _vm.CustomTargetLanguage = CustomLanguageTextBox.Text;
    }

    private void OnCustomLanguageLostFocus(object sender, RoutedEventArgs e)
    {
        if (_vm is null) return;
        _vm.CustomTargetLanguage = CustomLanguageTextBox.Text;
        var normalized = _vm.CustomTargetLanguage;
        if (CustomLanguageTextBox.Text != normalized)
        {
            _syncing = true;
            CustomLanguageTextBox.Text = normalized;
            _syncing = false;
        }
    }

    private void OnNativeLanguageChanged(object sender, SelectionChangedEventArgs e)
    {
        if (_syncing || _vm is null) return;
        if (NativeLanguageCombo.SelectedItem is ComboBoxItem { Tag: TranslationLanguage lang })
        {
            _vm.NativeLanguage = lang;
        }
    }

    private void OnDirectionChanged(object sender, SelectionChangedEventArgs e)
    {
        if (_syncing || _vm is null) return;
        if (DirectionCombo.SelectedItem is ComboBoxItem { Tag: TranslationDirection dir })
        {
            _vm.Direction = dir;
        }
    }
}

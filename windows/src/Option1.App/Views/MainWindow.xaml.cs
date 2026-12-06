using System.ComponentModel;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using Option1.App.Themes;
using Option1.App.ViewModels;

namespace Option1.App.Views;

public partial class MainWindow : Window
{
    private MainViewModel? _vm;
    private bool _allowRealClose;

    public MainWindow()
    {
        InitializeComponent();
        SourceInitialized += (_, _) => ThemeManager.ApplyWindowChrome(this);
    }

    internal void Bind(MainViewModel vm)
    {
        if (_vm is not null)
        {
            _vm.PropertyChanged -= OnVmPropertyChanged;
        }
        _vm = vm;
        _vm.PropertyChanged += OnVmPropertyChanged;

        QuickTranslateView.Bind(vm);
        LanguagesView.Bind(vm);
        PromptsView.Bind(vm);
        ModelView.Bind(vm);
        GeneralView.Bind(vm);
        Refresh();
    }

    public void SelectTabAndPresent(SettingsTab tab)
    {
        if (_vm is not null)
        {
            _vm.SelectedTab = tab;
        }
        if (!IsVisible)
        {
            Show();
        }
        if (WindowState == WindowState.Minimized)
        {
            WindowState = WindowState.Normal;
        }
        Activate();
    }

    public void PrepareForExit()
    {
        _allowRealClose = true;
        Close();
    }

    private void OnVmPropertyChanged(object? sender, PropertyChangedEventArgs e) => Refresh();

    private void Refresh()
    {
        if (_vm is null) return;

        PaneTitleText.Text = _vm.SelectedTabTitle;
        QuickTranslateView.Visibility = _vm.SelectedTab == SettingsTab.QuickTranslate ? Visibility.Visible : Visibility.Collapsed;
        LanguagesView.Visibility = _vm.SelectedTab == SettingsTab.Languages ? Visibility.Visible : Visibility.Collapsed;
        PromptsView.Visibility = _vm.SelectedTab == SettingsTab.Prompts ? Visibility.Visible : Visibility.Collapsed;
        ModelView.Visibility = _vm.SelectedTab == SettingsTab.Model ? Visibility.Visible : Visibility.Collapsed;
        GeneralView.Visibility = _vm.SelectedTab == SettingsTab.General ? Visibility.Visible : Visibility.Collapsed;

        StyleNavButton(NavQuickTranslate, _vm.SelectedTab == SettingsTab.QuickTranslate);
        StyleNavButton(NavLanguages, _vm.SelectedTab == SettingsTab.Languages);
        StyleNavButton(NavPrompts, _vm.SelectedTab == SettingsTab.Prompts);
        StyleNavButton(NavModel, _vm.SelectedTab == SettingsTab.Model);
        StyleNavButton(NavGeneral, _vm.SelectedTab == SettingsTab.General);

        UpdateBadge.Visibility = _vm.HasUpdateAvailable ? Visibility.Visible : Visibility.Collapsed;
        System.Windows.Automation.AutomationProperties.SetName(
            NavGeneral, _vm.HasUpdateAvailable ? "通用与外观，有可用新版本" : "通用与外观");
        StatusAnchorText.Text = _vm.ReadinessLabel;
        StatusDot.SetResourceReference(
            System.Windows.Shapes.Shape.FillProperty,
            _vm.IsReady ? "StatusGreenTextBrush" : "StatusAmberBrush");
    }

    private static void StyleNavButton(Button button, bool active)
    {
        button.FontWeight = active ? FontWeights.SemiBold : FontWeights.Medium;
        button.SetResourceReference(BackgroundProperty, active ? "NavActiveBrush" : "SidebarBrush");
        button.SetResourceReference(ForegroundProperty, active ? "TextPrimaryBrush" : "TextSecondaryBrush");
    }

    private void OnNavQuickTranslateClick(object sender, RoutedEventArgs e)
    {
        if (_vm is not null) _vm.SelectedTab = SettingsTab.QuickTranslate;
    }

    private void OnNavLanguagesClick(object sender, RoutedEventArgs e)
    {
        if (_vm is not null) _vm.SelectedTab = SettingsTab.Languages;
    }

    private void OnNavPromptsClick(object sender, RoutedEventArgs e)
    {
        if (_vm is not null) _vm.SelectedTab = SettingsTab.Prompts;
    }

    private void OnNavModelClick(object sender, RoutedEventArgs e)
    {
        if (_vm is not null) _vm.SelectedTab = SettingsTab.Model;
    }

    private void OnNavGeneralClick(object sender, RoutedEventArgs e)
    {
        if (_vm is not null) _vm.SelectedTab = SettingsTab.General;
    }

    private void OnStatusAnchorClick(object sender, MouseButtonEventArgs e)
    {
        if (_vm is null) return;
        _vm.SelectedTab = _vm.IsApiConfigured ? SettingsTab.QuickTranslate : SettingsTab.Model;
    }

    private void OnWindowClosing(object? sender, CancelEventArgs e)
    {
        if (_allowRealClose)
        {
            return;
        }
        e.Cancel = true;
        Hide();
    }
}

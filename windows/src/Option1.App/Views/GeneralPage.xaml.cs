using System.ComponentModel;
using System.Windows;
using System.Windows.Controls;
using Option1.App.Services;
using Option1.App.ViewModels;
using Option1.Core;

namespace Option1.App.Views;

public partial class GeneralPage : UserControl
{
    private MainViewModel? _vm;
    private bool _syncing;

    public GeneralPage()
    {
        InitializeComponent();

        AppearanceCombo.Items.Add(new ComboBoxItem { Content = AppAppearance.Dark.DisplayName(), Tag = AppAppearance.Dark });
        AppearanceCombo.Items.Add(new ComboBoxItem { Content = AppAppearance.Light.DisplayName(), Tag = AppAppearance.Light });
        AppearanceCombo.Items.Add(new ComboBoxItem { Content = AppAppearance.System.DisplayName(), Tag = AppAppearance.System });

        TrayActionCombo.Items.Add(new ComboBoxItem { Content = TrayClickAction.ShowQuickMenu.DisplayName(), Tag = TrayClickAction.ShowQuickMenu });
        TrayActionCombo.Items.Add(new ComboBoxItem { Content = TrayClickAction.OpenMainWindow.DisplayName(), Tag = TrayClickAction.OpenMainWindow });

        HudPositionCombo.Items.Add(new ComboBoxItem { Content = HudPosition.BottomCenter.DisplayName(), Tag = HudPosition.BottomCenter });
        HudPositionCombo.Items.Add(new ComboBoxItem { Content = HudPosition.NearCursor.DisplayName(), Tag = HudPosition.NearCursor });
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

        LaunchAtLoginToggle.IsChecked = _vm.LaunchAtLogin;
        AutoCheckUpdatesToggle.IsChecked = _vm.AutoCheckUpdates;
        CurrentVersionText.Text = $"当前版本 {_vm.CurrentVersionDisplay}";

        SelectCombo(AppearanceCombo, _vm.Appearance);
        SelectCombo(TrayActionCombo, _vm.TrayClickAction);
        SelectCombo(HudPositionCombo, _vm.HudPosition);

        RefreshUpdateSection(_vm.UpdateStatus);
        _syncing = false;
    }

    private void RefreshUpdateSection(AppUpdateStatus status)
    {
        var isBusy = status.IsBusy;
        CheckUpdateButton.IsEnabled = !isBusy;
        CheckUpdateButton.Content = status is AppUpdateStatus.Checking ? "检查中…" : "检查更新";

        UpdateActionPanel.Visibility = Visibility.Collapsed;
        UpdateProgressBar.Visibility = Visibility.Collapsed;
        UpdateProgressBar.IsIndeterminate = false;
        InstallUpdateButton.IsEnabled = true;
        InstallUpdateButton.Visibility = Visibility.Visible;

        switch (status)
        {
            case AppUpdateStatus.Idle:
                UpdateSummaryText.Text = "点击检查来自 GitHub Releases 的最新版本。";
                UpdateSummaryText.SetResourceReference(TextBlock.ForegroundProperty, "TextSecondaryBrush");
                break;
            case AppUpdateStatus.Checking:
                UpdateSummaryText.Text = "正在查询 GitHub Releases 最新版本…";
                UpdateSummaryText.SetResourceReference(TextBlock.ForegroundProperty, "TextSecondaryBrush");
                break;
            case AppUpdateStatus.UpToDate up:
                UpdateSummaryText.Text = $"已是最新版本（检查于 {up.CheckedAt.ToLocalTime():HH:mm}）";
                UpdateSummaryText.SetResourceReference(TextBlock.ForegroundProperty, "StatusGreenTextBrush");
                break;
            case AppUpdateStatus.Available avail:
                UpdateSummaryText.Text = $"发现新版本 {avail.Release.Version.DisplayString}";
                UpdateSummaryText.SetResourceReference(TextBlock.ForegroundProperty, "AccentInkBrush");
                ShowReleasePanel(avail.Release);
                break;
            case AppUpdateStatus.Downloading dl:
                var pctText = dl.Progress.HasValue ? $"{dl.Progress.Value * 100:F0}%" : "下载中";
                UpdateSummaryText.Text = $"正在下载 {dl.Release.Version.DisplayString}（{pctText}）…";
                UpdateSummaryText.SetResourceReference(TextBlock.ForegroundProperty, "AccentInkBrush");
                ShowReleasePanel(dl.Release);
                UpdateProgressBar.Visibility = Visibility.Visible;
                UpdateProgressBar.IsIndeterminate = !dl.Progress.HasValue;
                UpdateProgressBar.Value = dl.Progress ?? 0;
                InstallUpdateButton.IsEnabled = false;
                break;
            case AppUpdateStatus.Verifying ver:
                UpdateSummaryText.Text = $"正在校验 {ver.Release.Version.DisplayString} 的 SHA-256 签名…";
                UpdateSummaryText.SetResourceReference(TextBlock.ForegroundProperty, "AccentInkBrush");
                ShowReleasePanel(ver.Release);
                UpdateProgressBar.Visibility = Visibility.Visible;
                UpdateProgressBar.IsIndeterminate = true;
                InstallUpdateButton.IsEnabled = false;
                break;
            case AppUpdateStatus.Installing inst:
                UpdateSummaryText.Text = "校验通过，正在准备静默安装并重启…";
                UpdateSummaryText.SetResourceReference(TextBlock.ForegroundProperty, "StatusGreenTextBrush");
                ShowReleasePanel(inst.Release);
                UpdateProgressBar.Visibility = Visibility.Visible;
                UpdateProgressBar.IsIndeterminate = true;
                InstallUpdateButton.IsEnabled = false;
                break;
            case AppUpdateStatus.Failed failed:
                UpdateSummaryText.Text = failed.Message;
                UpdateSummaryText.SetResourceReference(TextBlock.ForegroundProperty, "StatusAmberBrush");
                UpdateActionPanel.Visibility = Visibility.Visible;
                if (failed.RetryRelease is not null)
                {
                    ReleaseNotesText.Text = string.IsNullOrWhiteSpace(failed.RetryRelease.ReleaseNotes)
                        ? "可重试应用内安装，或前往 GitHub 发布页手动下载安装。"
                        : failed.RetryRelease.ReleaseNotes;
                    InstallUpdateButton.Content = "重试更新";
                    InstallUpdateButton.Visibility = Visibility.Visible;
                }
                else
                {
                    ReleaseNotesText.Text = "若当前网络无法访问 GitHub，可打开发布页手动下载安装包。";
                    InstallUpdateButton.Visibility = Visibility.Collapsed;
                }
                break;
        }
    }

    private void ShowReleasePanel(AppReleaseInfo release)
    {
        UpdateActionPanel.Visibility = Visibility.Visible;
        InstallUpdateButton.Content = "立即更新并重启";
        ReleaseNotesText.Text = string.IsNullOrWhiteSpace(release.ReleaseNotes)
            ? $"{release.Title} 已发布，点击下方按钮将自动校验 SHA-256 并静默升级。"
            : release.ReleaseNotes;
    }

    private static void SelectCombo<T>(ComboBox combo, T target)
    {
        foreach (ComboBoxItem item in combo.Items)
        {
            if (item.Tag is T val && EqualityComparer<T>.Default.Equals(val, target))
            {
                combo.SelectedItem = item;
                break;
            }
        }
    }

    private void OnLaunchAtLoginClick(object sender, RoutedEventArgs e)
    {
        if (_syncing || _vm is null) return;
        _vm.LaunchAtLogin = LaunchAtLoginToggle.IsChecked == true;
    }

    private void OnAppearanceChanged(object sender, SelectionChangedEventArgs e)
    {
        if (_syncing || _vm is null) return;
        if (AppearanceCombo.SelectedItem is ComboBoxItem { Tag: AppAppearance app })
        {
            _vm.Appearance = app;
        }
    }

    private void OnTrayActionChanged(object sender, SelectionChangedEventArgs e)
    {
        if (_syncing || _vm is null) return;
        if (TrayActionCombo.SelectedItem is ComboBoxItem { Tag: TrayClickAction act })
        {
            _vm.TrayClickAction = act;
        }
    }

    private void OnHudPositionChanged(object sender, SelectionChangedEventArgs e)
    {
        if (_syncing || _vm is null) return;
        if (HudPositionCombo.SelectedItem is ComboBoxItem { Tag: HudPosition pos })
        {
            _vm.HudPosition = pos;
        }
    }

    private void OnAutoUpdateToggleClick(object sender, RoutedEventArgs e)
    {
        if (_syncing || _vm is null) return;
        _vm.AutoCheckUpdates = AutoCheckUpdatesToggle.IsChecked == true;
    }

    private void OnCheckUpdateClick(object sender, RoutedEventArgs e) => _vm?.CheckForUpdatesNow();
    private void OnInstallUpdateClick(object sender, RoutedEventArgs e) => _vm?.InstallAvailableUpdate();
    private void OnOpenReleasePageClick(object sender, RoutedEventArgs e) => _vm?.OpenReleasePage();
    private void OnQuitClick(object sender, RoutedEventArgs e) => _vm?.QuitApplication();
}

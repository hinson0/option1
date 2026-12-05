using System.ComponentModel;
using System.Windows;
using System.Windows.Controls;
using Option1.App.ViewModels;

namespace Option1.App.Views;

public partial class ModelPage : UserControl
{
    private MainViewModel? _vm;
    private bool _syncing;

    public ModelPage()
    {
        InitializeComponent();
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

        if (ApiKeyBox.Password != _vm.ApiKey)
        {
            ApiKeyBox.Password = _vm.ApiKey;
        }
        if (BaseUrlBox.Text != _vm.BaseUrl)
        {
            BaseUrlBox.Text = _vm.BaseUrl;
        }
        if (ModelBox.Text != _vm.Model)
        {
            ModelBox.Text = _vm.Model;
        }

        if (_vm.IsUsingEnvApiKey)
        {
            EnvKeyHintText.Text = "已检测到环境变量 DEEPSEEK_API_KEY，当前留空即可直接使用。";
            EnvKeyHintText.SetResourceReference(TextBlock.ForegroundProperty, "StatusGreenTextBrush");
        }
        else
        {
            EnvKeyHintText.Text = "留空时若使用 DeepSeek 官方地址，将自动读取系统环境变量 DEEPSEEK_API_KEY。";
            EnvKeyHintText.SetResourceReference(TextBlock.ForegroundProperty, "TextSecondaryBrush");
        }

        TestConnectionButton.IsEnabled = !_vm.IsTestingConnection;
        TestConnectionButton.Content = _vm.IsTestingConnection ? "测试中…" : "测试连接";

        if (!string.IsNullOrWhiteSpace(_vm.ConnectionTestMessage))
        {
            TestResultText.Text = _vm.ConnectionTestMessage;
            TestResultText.Visibility = Visibility.Visible;
            TestResultText.SetResourceReference(
                TextBlock.ForegroundProperty,
                _vm.IsTestingConnection
                    ? "TextSecondaryBrush"
                    : (_vm.ConnectionTestSuccess ? "StatusGreenTextBrush" : "StatusAmberBrush"));
        }
        else
        {
            TestResultText.Visibility = Visibility.Collapsed;
        }

        _syncing = false;
    }

    private void OnApiKeyPasswordChanged(object sender, RoutedEventArgs e)
    {
        if (_syncing || _vm is null) return;
        _vm.ApiKey = ApiKeyBox.Password;
    }

    private void OnBaseUrlTextChanged(object sender, TextChangedEventArgs e)
    {
        if (_syncing || _vm is null) return;
        _vm.BaseUrl = BaseUrlBox.Text;
    }

    private void OnModelTextChanged(object sender, TextChangedEventArgs e)
    {
        if (_syncing || _vm is null) return;
        _vm.Model = ModelBox.Text;
    }

    private async void OnTestConnectionClick(object sender, RoutedEventArgs e)
    {
        if (_vm is null) return;
        try
        {
            await _vm.TestConnectionAsync();
        }
        catch (Exception ex)
        {
            TestResultText.Text = $"测试失败：{ex.Message}";
            TestResultText.Visibility = Visibility.Visible;
            TestResultText.SetResourceReference(TextBlock.ForegroundProperty, "StatusAmberBrush");
        }
    }
}

using System.Runtime.Versioning;
using System.Windows;
using System.Windows.Interop;
using System.Windows.Media;
using Microsoft.Win32;
using Option1.App.Native;
using Option1.Core;

namespace Option1.App.Themes;

[SupportedOSPlatform("windows")]
internal static class ThemeManager
{
    private const string PersonalizeKeyPath = @"Software\Microsoft\Windows\CurrentVersion\Themes\Personalize";

    public static bool IsDarkActive { get; private set; } = true;

    public static void Apply(AppAppearance appearance, Window? mainWindow = null)
    {
        var isDark = appearance switch
        {
            AppAppearance.Dark => true,
            AppAppearance.Light => false,
            AppAppearance.System => !IsSystemLightTheme(),
            _ => true
        };
        IsDarkActive = isDark;

        var res = Application.Current.Resources;
        if (isDark)
        {
            SetBrush(res, "SidebarBrush", "#1B1B1E");
            SetBrush(res, "CanvasBrush", "#131315");
            SetBrush(res, "CardBrush", "#222225");
            SetBrush(res, "ControlRecessBrush", "#303035");
            SetBrush(res, "PreviewWellBrush", "#17171A");
            SetBrush(res, "NavActiveBrush", "#2E2E33");
            SetBrush(res, "BorderBrushSubtle", "#12FFFFFF");
            SetBrush(res, "BorderBrushStrong", "#26FFFFFF");
            SetBrush(res, "TextPrimaryBrush", "#F2F2F5");
            SetBrush(res, "TextSecondaryBrush", "#A6A6B0");
            SetBrush(res, "TextTertiaryBrush", "#8F8F9B");
            SetBrush(res, "AccentFillBrush", "#2563EB");
            SetBrush(res, "AccentInkBrush", "#82B1FF");
            SetBrush(res, "AccentSoftBrush", "#262563EB");
            SetBrush(res, "StatusGreenTextBrush", "#32D583");
            SetBrush(res, "StatusGreenFillBrush", "#15803D");
            SetBrush(res, "StatusGreenSoftBrush", "#2432D583");
            SetBrush(res, "StatusAmberBrush", "#F59E0B");
            SetBrush(res, "StatusRedBrush", "#F87171");
        }
        else
        {
            SetBrush(res, "SidebarBrush", "#F3F4F6");
            SetBrush(res, "CanvasBrush", "#FAFAFC");
            SetBrush(res, "CardBrush", "#FFFFFF");
            SetBrush(res, "ControlRecessBrush", "#ECEEF2");
            SetBrush(res, "PreviewWellBrush", "#F1F3F7");
            SetBrush(res, "NavActiveBrush", "#E4E7EE");
            SetBrush(res, "BorderBrushSubtle", "#14111827");
            SetBrush(res, "BorderBrushStrong", "#29111827");
            SetBrush(res, "TextPrimaryBrush", "#141518");
            SetBrush(res, "TextSecondaryBrush", "#50545F");
            SetBrush(res, "TextTertiaryBrush", "#636875");
            SetBrush(res, "AccentFillBrush", "#1D4ED8");
            SetBrush(res, "AccentInkBrush", "#1D4ED8");
            SetBrush(res, "AccentSoftBrush", "#1F1D4ED8");
            SetBrush(res, "StatusGreenTextBrush", "#15803D");
            SetBrush(res, "StatusGreenFillBrush", "#15803D");
            SetBrush(res, "StatusGreenSoftBrush", "#1F15803D");
            SetBrush(res, "StatusAmberBrush", "#B45309");
            SetBrush(res, "StatusRedBrush", "#DC2626");
        }

        if (mainWindow is not null)
        {
            ApplyWindowChrome(mainWindow);
        }
    }

    public static void ApplyWindowChrome(Window window)
    {
        var hwnd = new WindowInteropHelper(window).Handle;
        if (hwnd != 0)
        {
            Win32Interop.ApplyImmersiveDarkMode(hwnd, IsDarkActive);
        }
    }

    private static bool IsSystemLightTheme()
    {
        try
        {
            using var key = Registry.CurrentUser.OpenSubKey(PersonalizeKeyPath, writable: false);
            var val = key?.GetValue("AppsUseLightTheme");
            return val is int i && i == 1;
        }
        catch
        {
            return false;
        }
    }

    private static void SetBrush(ResourceDictionary resources, string key, string hex)
    {
        var color = (Color)ColorConverter.ConvertFromString(hex);
        if (resources[key] is SolidColorBrush existing && !existing.IsFrozen)
        {
            existing.Color = color;
        }
        else
        {
            resources[key] = new SolidColorBrush(color);
        }
    }
}

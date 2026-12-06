using System.IO;
using System.Runtime.InteropServices;
using Option1.App.Native;
using Option1.Core;

namespace Option1.App.Services;

internal sealed class TrayIconManager : IDisposable
{
    private const uint TrayIconId = 1;
    private const uint MenuOpenMain = 1001;
    private const uint MenuUpdateAvailable = 1002;
    private const uint MenuStatusInPlace = 1003;
    private const uint MenuStatusPopup = 1004;
    private const uint MenuQuit = 1005;
    private const uint MenuLanguageHeader = 1006;
    private const uint MenuLanguageBase = 2000;

    private readonly NativeMessageWindow _messageWindow;
    private nint _hIcon;
    private bool _added;
    private string _inPlaceDisplay = "Ctrl+1";
    private string _inPlaceStyleLabel = "口语化";
    private string _popupDisplay = "Ctrl+2";
    private string _popupStyleLabel = "书面";
    private TranslationBehaviorConfig _translationConfig = TranslationBehaviorConfig.Default;
    private string? _availableUpdateTag;
    private bool _isBusy;

    public event Action? OpenMainWindowRequested;
    public event Action? OpenUpdateSectionRequested;
    public event Action<TargetLanguageChoice>? TargetLanguageSelected;
    public event Action? QuitRequested;

    public Func<bool> PreferOpenMainOnLeftClick { get; set; } = () => false;

    public TrayIconManager(NativeMessageWindow messageWindow)
    {
        _messageWindow = messageWindow;
        _messageWindow.TrayLeftClick += OnLeftClick;
        _messageWindow.TrayRightClick += ShowContextMenu;
        _messageWindow.TaskbarRestarted += OnTaskbarRestarted;

        _hIcon = LoadTrayIcon();
        RegisterTrayIcon();
    }

    public void UpdateState(
        string inPlaceHotkey,
        string inPlaceStyleLabel,
        string popupHotkey,
        string popupStyleLabel,
        TranslationBehaviorConfig translationConfig,
        string? availableUpdateTag,
        bool isBusy)
    {
        _inPlaceDisplay = inPlaceHotkey;
        _inPlaceStyleLabel = inPlaceStyleLabel;
        _popupDisplay = popupHotkey;
        _popupStyleLabel = popupStyleLabel;
        _translationConfig = translationConfig;
        _availableUpdateTag = availableUpdateTag;
        _isBusy = isBusy;
        RefreshTooltip();
    }

    private void OnLeftClick()
    {
        if (PreferOpenMainOnLeftClick())
        {
            OpenMainWindowRequested?.Invoke();
        }
        else
        {
            ShowContextMenu();
        }
    }

    private void OnTaskbarRestarted()
    {
        _added = false;
        RegisterTrayIcon();
    }

    private void RegisterTrayIcon()
    {
        if (_added) return;
        var data = CreateNotifyData();
        data.uFlags = Win32Interop.NifMessage | Win32Interop.NifTip | Win32Interop.NifShowTip | (_hIcon != 0 ? Win32Interop.NifIcon : 0u);
        data.uCallbackMessage = Win32Interop.WmAppTray;
        data.hIcon = _hIcon;
        data.szTip = BuildTooltipText();

        if (Win32Interop.Shell_NotifyIconW(Win32Interop.NimAdd, ref data))
        {
            _added = true;
            data.uTimeoutOrVersion = Win32Interop.NotifyIconVersion4;
            Win32Interop.Shell_NotifyIconW(Win32Interop.NimSetVersion, ref data);
        }
    }

    private void RefreshTooltip()
    {
        if (!_added) return;
        var data = CreateNotifyData();
        data.uFlags = Win32Interop.NifTip | Win32Interop.NifShowTip;
        data.szTip = BuildTooltipText();
        Win32Interop.Shell_NotifyIconW(Win32Interop.NimModify, ref data);
    }

    private string BuildTooltipText()
    {
        var targetLabel = _translationConfig.ResolvedTargetLanguage.DisplayName;
        var baseTip = _isBusy
            ? $"option1 · 正在翻译（{targetLabel}）…"
            : $"option1 · {targetLabel} · {_inPlaceDisplay} ({_inPlaceStyleLabel}) / 浮窗 {_popupDisplay} ({_popupStyleLabel})";
        return baseTip.Length > 120 ? baseTip[..120] : baseTip;
    }

    private Win32Interop.NOTIFYICONDATAW CreateNotifyData() => new()
    {
        cbSize = (uint)Marshal.SizeOf<Win32Interop.NOTIFYICONDATAW>(),
        hWnd = _messageWindow.Handle,
        uID = TrayIconId
    };

    private void ShowContextMenu()
    {
        var menu = Win32Interop.CreatePopupMenu();
        if (menu == 0) return;

        nint greenDotBitmap = 0;
        nint moreMenu = 0;
        var languageCommands = new Dictionary<uint, TargetLanguageChoice>();
        uint nextLangCmd = MenuLanguageBase;

        try
        {
            Win32Interop.AppendMenuW(menu, Win32Interop.MfString, MenuOpenMain, "打开 option1 设置…");
            if (!string.IsNullOrWhiteSpace(_availableUpdateTag))
            {
                Win32Interop.AppendMenuW(menu, Win32Interop.MfString, MenuUpdateAvailable, $"发现新版本 {_availableUpdateTag}…");
                greenDotBitmap = CreateGreenDotBitmap();
                if (greenDotBitmap != 0)
                {
                    var mii = new Win32Interop.MENUITEMINFOW
                    {
                        cbSize = (uint)Marshal.SizeOf<Win32Interop.MENUITEMINFOW>(),
                        fMask = Win32Interop.MiimBitmap,
                        hbmpItem = greenDotBitmap
                    };
                    Win32Interop.SetMenuItemInfoW(menu, MenuUpdateAvailable, fByPosition: false, ref mii);
                }
            }
            Win32Interop.AppendMenuW(menu, Win32Interop.MfSeparator, 0, null);

            var resolved = _translationConfig.ResolvedTargetLanguage;
            var activeChoice = _translationConfig.EffectiveTargetChoice;
            Win32Interop.AppendMenuW(menu, Win32Interop.MfString | Win32Interop.MfGrayed, MenuLanguageHeader, $"目标语言（当前：{resolved.DisplayName}）");

            var quickLanguages = _translationConfig.QuickTargetLanguages;
            foreach (var lang in quickLanguages)
            {
                var choice = new TargetLanguageChoice.Preset(lang);
                var cmdId = nextLangCmd++;
                languageCommands[cmdId] = choice;
                var flags = Win32Interop.MfString | (Equals(activeChoice, choice) ? Win32Interop.MfChecked : 0u);
                Win32Interop.AppendMenuW(menu, flags, cmdId, lang.DisplayName());
            }

            if (activeChoice is TargetLanguageChoice.Preset activePreset && !quickLanguages.Contains(activePreset.Value))
            {
                var cmdId = nextLangCmd++;
                languageCommands[cmdId] = activeChoice;
                Win32Interop.AppendMenuW(menu, Win32Interop.MfString | Win32Interop.MfChecked, cmdId, activePreset.Value.DisplayName());
            }
            else if (activeChoice is TargetLanguageChoice.Custom)
            {
                var cmdId = nextLangCmd++;
                languageCommands[cmdId] = TargetLanguageChoice.Custom.Instance;
                var customLabel = _translationConfig.HasNonEmptyCustomTargetLanguage
                    ? $"自定义：{resolved.DisplayName}"
                    : "自定义（未填写）";
                Win32Interop.AppendMenuW(menu, Win32Interop.MfString | Win32Interop.MfChecked, cmdId, customLabel);
            }

            moreMenu = Win32Interop.CreatePopupMenu();
            if (moreMenu != 0)
            {
                foreach (var lang in _translationConfig.MoreTargetLanguages)
                {
                    var choice = new TargetLanguageChoice.Preset(lang);
                    var cmdId = nextLangCmd++;
                    languageCommands[cmdId] = choice;
                    var flags = Win32Interop.MfString | (Equals(activeChoice, choice) ? Win32Interop.MfChecked : 0u);
                    Win32Interop.AppendMenuW(moreMenu, flags, cmdId, lang.DisplayName());
                }
                Win32Interop.AppendMenuW(moreMenu, Win32Interop.MfSeparator, 0, null);
                var customCmdId = nextLangCmd++;
                languageCommands[customCmdId] = TargetLanguageChoice.Custom.Instance;
                var customSubLabel = _translationConfig.HasNonEmptyCustomTargetLanguage
                    ? $"自定义（{ResolvedTargetLanguage.SanitizeCustomName(_translationConfig.CustomTargetLanguage)}）"
                    : "自定义…";
                var customFlags = Win32Interop.MfString | (activeChoice is TargetLanguageChoice.Custom ? Win32Interop.MfChecked : 0u);
                Win32Interop.AppendMenuW(moreMenu, customFlags, customCmdId, customSubLabel);
                if (Win32Interop.AppendMenuW(menu, Win32Interop.MfPopup, (nuint)moreMenu, "更多语言…"))
                {
                    moreMenu = 0; // The parent menu now owns the submenu.
                }
            }

            Win32Interop.AppendMenuW(menu, Win32Interop.MfSeparator, 0, null);
            Win32Interop.AppendMenuW(menu, Win32Interop.MfString | Win32Interop.MfGrayed, MenuStatusInPlace, $"原地翻译（{_inPlaceStyleLabel}）\t{_inPlaceDisplay}");
            Win32Interop.AppendMenuW(menu, Win32Interop.MfString | Win32Interop.MfGrayed, MenuStatusPopup, $"浮窗对照（{_popupStyleLabel}）\t{_popupDisplay}");
            Win32Interop.AppendMenuW(menu, Win32Interop.MfSeparator, 0, null);
            Win32Interop.AppendMenuW(menu, Win32Interop.MfString, MenuQuit, "退出 option1");

            Win32Interop.GetCursorPos(out var pt);
            Win32Interop.SetForegroundWindow(_messageWindow.Handle);
            var cmd = Win32Interop.TrackPopupMenuEx(
                menu,
                Win32Interop.TpmReturnCmd | Win32Interop.TpmRightButton | Win32Interop.TpmRightAlign | Win32Interop.TpmBottomAlign,
                pt.X,
                pt.Y,
                _messageWindow.Handle,
                0);
            Win32Interop.PostMessageW(_messageWindow.Handle, 0, 0, 0);

            var selectedCmd = (uint)cmd;
            if (languageCommands.TryGetValue(selectedCmd, out var chosenLanguage))
            {
                TargetLanguageSelected?.Invoke(chosenLanguage);
            }
            else
            {
                switch (selectedCmd)
                {
                    case MenuOpenMain:
                        OpenMainWindowRequested?.Invoke();
                        break;
                    case MenuUpdateAvailable:
                        OpenUpdateSectionRequested?.Invoke();
                        break;
                    case MenuQuit:
                        QuitRequested?.Invoke();
                        break;
                }
            }
        }
        finally
        {
            if (moreMenu != 0) Win32Interop.DestroyMenu(moreMenu);
            Win32Interop.DestroyMenu(menu);
            if (greenDotBitmap != 0)
            {
                Win32Interop.DeleteObject(greenDotBitmap);
            }
        }
    }

    private static nint CreateGreenDotBitmap()
    {
        const int size = 12;
        const int bytesPerPixel = 4;
        const double center = (size - 1) / 2.0;
        const double radius = 4.0;
        var pixels = new byte[size * size * bytesPerPixel];

        for (int y = 0; y < size; y++)
        {
            for (int x = 0; x < size; x++)
            {
                var dx = x - center;
                var dy = y - center;
                var distance = Math.Sqrt(dx * dx + dy * dy);
                var coverage = Math.Clamp(radius + 0.5 - distance, 0.0, 1.0);
                var alpha = (int)Math.Round(coverage * 255);
                var offset = (y * size + x) * bytesPerPixel;

                // Premultiplied BGRA for #22C55E.
                pixels[offset] = (byte)(0x5E * alpha / 255);
                pixels[offset + 1] = (byte)(0xC5 * alpha / 255);
                pixels[offset + 2] = (byte)(0x22 * alpha / 255);
                pixels[offset + 3] = (byte)alpha;
            }
        }

        var info = new Win32Interop.BITMAPINFO
        {
            bmiHeader = new Win32Interop.BITMAPINFOHEADER
            {
                biSize = (uint)Marshal.SizeOf<Win32Interop.BITMAPINFOHEADER>(),
                biWidth = size,
                biHeight = -size,
                biPlanes = 1,
                biBitCount = bytesPerPixel * 8,
                biCompression = Win32Interop.BiRgb
            }
        };
        var bitmap = Win32Interop.CreateDIBSection(0, ref info, Win32Interop.DibRgbColors, out var bits, 0, 0);
        if (bitmap == 0) return 0;

        try
        {
            Marshal.Copy(pixels, 0, bits, pixels.Length);
            return bitmap;
        }
        catch
        {
            Win32Interop.DeleteObject(bitmap);
            throw;
        }
    }

    private static nint LoadTrayIcon()
    {
        var iconFile = Path.Combine(AppContext.BaseDirectory, "AppIcon.ico");
        if (File.Exists(iconFile))
        {
            var icon = Win32Interop.LoadImageW(0, iconFile, Win32Interop.ImageIcon, 16, 16, Win32Interop.LrLoadFromFile);
            if (icon != 0)
            {
                return icon;
            }
        }

        var exePath = Environment.ProcessPath;
        if (!string.IsNullOrWhiteSpace(exePath))
        {
            var smallIcons = new nint[1];
            if (Win32Interop.ExtractIconExW(exePath, 0, null, smallIcons, 1) > 0 && smallIcons[0] != 0)
            {
                return smallIcons[0];
            }
        }
        return 0;
    }

    public void Dispose()
    {
        _messageWindow.TrayLeftClick -= OnLeftClick;
        _messageWindow.TrayRightClick -= ShowContextMenu;
        _messageWindow.TaskbarRestarted -= OnTaskbarRestarted;

        if (_added)
        {
            var data = CreateNotifyData();
            Win32Interop.Shell_NotifyIconW(Win32Interop.NimDelete, ref data);
            _added = false;
        }

        if (_hIcon != 0)
        {
            Win32Interop.DestroyIcon(_hIcon);
            _hIcon = 0;
        }
    }
}

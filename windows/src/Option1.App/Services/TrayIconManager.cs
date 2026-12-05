using System.IO;
using System.Runtime.InteropServices;
using Option1.App.Native;

namespace Option1.App.Services;

internal sealed class TrayIconManager : IDisposable
{
    private const uint TrayIconId = 1;
    private const uint MenuOpenMain = 1001;
    private const uint MenuUpdateAvailable = 1002;
    private const uint MenuStatusColloquial = 1003;
    private const uint MenuStatusPersona = 1004;
    private const uint MenuQuit = 1005;
    private const uint MenuStatusPopup = 1006;
    private const uint NifShowTip = 0x00000080;

    private readonly NativeMessageWindow _messageWindow;
    private nint _hIcon;
    private bool _added;
    private string _colloquialDisplay = "Ctrl+1";
    private string _personaDisplay = "Ctrl+2";
    private string _popupDisplay = "Ctrl+3";
    private string _personaLabel = "计算机";
    private string? _availableUpdateTag;
    private bool _isBusy;

    public event Action? OpenMainWindowRequested;
    public event Action? OpenUpdateSectionRequested;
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

    public void UpdateState(string colloquialHotkey, string personaHotkey, string popupHotkey, string personaLabel, string? availableUpdateTag, bool isBusy)
    {
        _colloquialDisplay = colloquialHotkey;
        _personaDisplay = personaHotkey;
        _popupDisplay = popupHotkey;
        _personaLabel = personaLabel;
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
        data.uFlags = Win32Interop.NifMessage | Win32Interop.NifTip | NifShowTip | (_hIcon != 0 ? Win32Interop.NifIcon : 0u);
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
        data.uFlags = Win32Interop.NifTip | NifShowTip;
        data.szTip = BuildTooltipText();
        Win32Interop.Shell_NotifyIconW(Win32Interop.NimModify, ref data);
    }

    private string BuildTooltipText()
    {
        var baseTip = _isBusy
            ? "option1 · 正在翻译…"
            : $"option1 · {_colloquialDisplay} / {_personaDisplay} ({_personaLabel}) / 浮窗 {_popupDisplay}";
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

        try
        {
            Win32Interop.AppendMenuW(menu, Win32Interop.MfString, MenuOpenMain, "打开 option1 设置…");
            if (!string.IsNullOrWhiteSpace(_availableUpdateTag))
            {
                Win32Interop.AppendMenuW(menu, Win32Interop.MfString, MenuUpdateAvailable, $"发现新版本 {_availableUpdateTag}…");
            }
            Win32Interop.AppendMenuW(menu, Win32Interop.MfSeparator, 0, null);
            Win32Interop.AppendMenuW(menu, Win32Interop.MfString | Win32Interop.MfGrayed, MenuStatusColloquial, $"口语模式\t{_colloquialDisplay}");
            Win32Interop.AppendMenuW(menu, Win32Interop.MfString | Win32Interop.MfGrayed, MenuStatusPersona, $"风格（{_personaLabel}）\t{_personaDisplay}");
            Win32Interop.AppendMenuW(menu, Win32Interop.MfString | Win32Interop.MfGrayed, MenuStatusPopup, $"浮窗对照（{_personaLabel}）\t{_popupDisplay}");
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

            switch ((uint)cmd)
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
        finally
        {
            Win32Interop.DestroyMenu(menu);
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

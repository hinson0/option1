using System.Windows.Interop;
using Option1.App.Native;

namespace Option1.App.Services;

internal sealed class NativeMessageWindow : IDisposable
{
    public const string ShowMainWindowMessageName = "Option1.ShowMainWindow.v1";

    private readonly HwndSource _source;
    private readonly uint _taskbarCreatedMessage;
    private readonly uint _showMainWindowMessage;

    public nint Handle => _source.Handle;

    public event Action<int>? HotkeyPressed;
    public event Action? TrayLeftClick;
    public event Action? TrayRightClick;
    public event Action? TaskbarRestarted;
    public event Action? ShowMainWindowRequested;

    public NativeMessageWindow()
    {
        _taskbarCreatedMessage = Win32Interop.RegisterWindowMessageW("TaskbarCreated");
        _showMainWindowMessage = Win32Interop.RegisterWindowMessageW(ShowMainWindowMessageName);

        var parameters = new HwndSourceParameters("Option1MessageWindow")
        {
            Width = 0,
            Height = 0,
            PositionX = 0,
            PositionY = 0,
            WindowStyle = 0
        };
        _source = new HwndSource(parameters);
        _source.AddHook(WndProc);
    }

    public static void BroadcastShowMainWindow()
    {
        var msg = Win32Interop.RegisterWindowMessageW(ShowMainWindowMessageName);
        if (msg != 0)
        {
            Win32Interop.PostMessageW(Win32Interop.HwndBroadcast, msg, 0, 0);
        }
    }

    private nint WndProc(nint hwnd, int msg, nint wParam, nint lParam, ref bool handled)
    {
        if (msg == Win32Interop.WmHotkey)
        {
            HotkeyPressed?.Invoke((int)wParam);
            handled = true;
            return 0;
        }

        if (msg == Win32Interop.WmAppTray)
        {
            var eventId = (int)(lParam.ToInt64() & 0xFFFF);
            if (eventId == Win32Interop.WmLButtonUp || eventId == Win32Interop.WmLButtonDblClk)
            {
                TrayLeftClick?.Invoke();
                handled = true;
            }
            else if (eventId == Win32Interop.WmRButtonUp || eventId == Win32Interop.WmContextMenu)
            {
                TrayRightClick?.Invoke();
                handled = true;
            }
            return 0;
        }

        if (_taskbarCreatedMessage != 0 && (uint)msg == _taskbarCreatedMessage)
        {
            TaskbarRestarted?.Invoke();
            handled = true;
            return 0;
        }

        if (_showMainWindowMessage != 0 && (uint)msg == _showMainWindowMessage)
        {
            ShowMainWindowRequested?.Invoke();
            handled = true;
            return 0;
        }

        return 0;
    }

    public void Dispose()
    {
        _source.RemoveHook(WndProc);
        _source.Dispose();
    }
}

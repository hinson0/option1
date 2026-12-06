using Option1.App.Native;
using Option1.Core;

namespace Option1.App.Services;

internal sealed class HotkeyManager : IDisposable
{
    public const int InPlaceSlotId = 1;
    public const int PopupSlotId = 2;

    private readonly NativeMessageWindow _messageWindow;
    private HotkeyConfig _currentConfig = HotkeyConfig.Default;
    private bool _suspended;

    public event Action? InPlaceTriggered;
    public event Action? PopupTriggered;

    public string? LastError { get; private set; }

    public HotkeyManager(NativeMessageWindow messageWindow)
    {
        _messageWindow = messageWindow;
        _messageWindow.HotkeyPressed += OnHotkeyPressed;
    }

    public string? Apply(HotkeyConfig config)
    {
        _currentConfig = config;
        UnregisterAll();

        if (_suspended)
        {
            LastError = null;
            return null;
        }

        var errors = new List<string>(2);
        if (!RegisterSlot(InPlaceSlotId, config.InPlace))
        {
            errors.Add($"原地翻译快捷键 {config.InPlace.CompactDisplayString} 注册失败（可能被其他软件占用）");
        }
        if (config.Popup == config.InPlace)
        {
            errors.Add($"浮窗对照快捷键 {config.Popup.CompactDisplayString} 与其他槽位重复");
        }
        else if (!RegisterSlot(PopupSlotId, config.Popup))
        {
            errors.Add($"浮窗对照快捷键 {config.Popup.CompactDisplayString} 注册失败（可能被其他软件占用）");
        }

        LastError = errors.Count == 0 ? null : string.Join("；", errors);
        return LastError;
    }

    public void Suspend()
    {
        if (_suspended) return;
        _suspended = true;
        UnregisterAll();
    }

    public string? Resume()
    {
        if (!_suspended) return LastError;
        _suspended = false;
        return Apply(_currentConfig);
    }

    private bool RegisterSlot(int id, HotkeyBinding binding)
    {
        if (binding.Validate() is not null)
        {
            return false;
        }
        return Win32Interop.RegisterHotKey(
            _messageWindow.Handle,
            id,
            binding.Modifiers.Win32FlagsWithNoRepeat(),
            binding.VirtualKeyCode);
    }

    private void UnregisterAll()
    {
        Win32Interop.UnregisterHotKey(_messageWindow.Handle, InPlaceSlotId);
        Win32Interop.UnregisterHotKey(_messageWindow.Handle, PopupSlotId);
    }

    private void OnHotkeyPressed(int id)
    {
        if (_suspended) return;
        switch (id)
        {
            case InPlaceSlotId:
                InPlaceTriggered?.Invoke();
                break;
            case PopupSlotId:
                PopupTriggered?.Invoke();
                break;
        }
    }

    public void Dispose()
    {
        _messageWindow.HotkeyPressed -= OnHotkeyPressed;
        UnregisterAll();
    }
}

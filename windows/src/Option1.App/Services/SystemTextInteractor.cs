using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Automation.Text;
using System.Windows.Threading;
using Option1.App.Native;
using Option1.Core;

namespace Option1.App.Services;

internal sealed class SystemTextInteractor : ITextInteractor
{
    private readonly Dispatcher _dispatcher;

    public SystemTextInteractor(Dispatcher? dispatcher = null)
    {
        _dispatcher = dispatcher ?? Application.Current.Dispatcher;
    }

    public Task<(nint WindowHandle, int ProcessId)?> ForegroundWindowIdentityAsync(CancellationToken cancellationToken = default)
    {
        var hwnd = Win32Interop.GetForegroundWindow();
        if (hwnd == 0)
        {
            return Task.FromResult<(nint, int)?>(null);
        }
        _ = Win32Interop.GetWindowThreadProcessId(hwnd, out var pid);
        return Task.FromResult<(nint, int)?>((hwnd, pid));
    }

    public async Task<CapturedText?> CaptureSelectionOrWholeBoxAsync(CancellationToken cancellationToken = default)
    {
        var uiaTask = Task.Run(() => InspectFocusedTargetKind(), cancellationToken);
        _ = uiaTask.ContinueWith(_ => { }, TaskContinuationOptions.OnlyOnFaulted);

        var completed = await Task.WhenAny(uiaTask, Task.Delay(250, cancellationToken)).ConfigureAwait(false);
        var targetKind = completed == uiaTask
            ? await uiaTask.ConfigureAwait(false)
            : FocusedTargetKind.Editable;

        if (targetKind == FocusedTargetKind.Password)
        {
            return null;
        }

        await WaitForTriggerModifiersReleasedAsync(cancellationToken).ConfigureAwait(false);

        var isReadOnly = targetKind == FocusedTargetKind.ReadOnly;

        // 1. Selection-first probe via Ctrl+C
        var selected = await CopyAndReadChangeAsync(isReadOnly ? 180 : 150, cancellationToken).ConfigureAwait(false);
        if (!string.IsNullOrWhiteSpace(selected))
        {
            return new CapturedText(selected, FromSelection: true, IsEditableTarget: !isReadOnly);
        }

        // Never issue Ctrl+A on read-only targets
        if (isReadOnly)
        {
            return null;
        }

        // 2. Fallback to whole input box via Ctrl+A then Ctrl+C
        SendCtrlCombo(Win32Interop.VkA);
        await Task.Delay(35, cancellationToken).ConfigureAwait(false);

        var wholeBox = await CopyAndReadChangeAsync(180, cancellationToken).ConfigureAwait(false);
        if (!string.IsNullOrWhiteSpace(wholeBox))
        {
            return new CapturedText(wholeBox, FromSelection: false, IsEditableTarget: true);
        }

        return null;
    }

    public async Task PasteAndSettleAsync(CancellationToken cancellationToken = default)
    {
        SendCtrlCombo(Win32Interop.VkV);
        await Task.Delay(160, cancellationToken).ConfigureAwait(false);
    }

    private async Task<string?> CopyAndReadChangeAsync(int timeoutMs, CancellationToken cancellationToken)
    {
        var beforeSeq = Win32Interop.GetClipboardSequenceNumber();
        SendCtrlCombo(Win32Interop.VkC);

        var steps = Math.Max(1, timeoutMs / 10);
        for (var i = 0; i < steps; i++)
        {
            await Task.Delay(10, cancellationToken).ConfigureAwait(false);
            if (Win32Interop.GetClipboardSequenceNumber() != beforeSeq)
            {
                var text = await ReadClipboardTextOnStaAsync().ConfigureAwait(false);
                return text;
            }
        }
        return null;
    }

    private Task<string?> ReadClipboardTextOnStaAsync()
    {
        if (_dispatcher.CheckAccess())
        {
            return Task.FromResult(ReadClipboardTextSync());
        }
        return _dispatcher.InvokeAsync(ReadClipboardTextSync).Task;
    }

    private static string? ReadClipboardTextSync()
    {
        for (var i = 0; i < 6; i++)
        {
            if (Win32Interop.OpenClipboard(0))
            {
                try
                {
                    var handle = Win32Interop.GetClipboardData(Win32Interop.CfUnicodeText);
                    if (handle == 0)
                    {
                        return null;
                    }
                    var ptr = Win32Interop.GlobalLock(handle);
                    if (ptr == 0)
                    {
                        return null;
                    }
                    try
                    {
                        return Marshal.PtrToStringUni(ptr);
                    }
                    finally
                    {
                        Win32Interop.GlobalUnlock(handle);
                    }
                }
                finally
                {
                    Win32Interop.CloseClipboard();
                }
            }
            Thread.Sleep(10);
        }
        return null;
    }

    private static readonly ushort[] TriggerModifierKeys =
    [
        Win32Interop.VkControl, Win32Interop.VkLControl, Win32Interop.VkRControl,
        Win32Interop.VkMenu, Win32Interop.VkLMenu, Win32Interop.VkRMenu,
        Win32Interop.VkShift, Win32Interop.VkLShift, Win32Interop.VkRShift,
        Win32Interop.VkLWin, Win32Interop.VkRWin
    ];

    private static async Task WaitForTriggerModifiersReleasedAsync(CancellationToken cancellationToken)
    {
        for (var attempt = 0; attempt < 24; attempt++)
        {
            var anyDown = false;
            foreach (var vk in TriggerModifierKeys)
            {
                if (Win32Interop.IsKeyDown(vk))
                {
                    anyDown = true;
                    break;
                }
            }
            if (!anyDown)
            {
                break;
            }
            await Task.Delay(15, cancellationToken).ConfigureAwait(false);
        }

        await Task.Delay(25, cancellationToken).ConfigureAwait(false);
    }

    private static void SendCtrlCombo(ushort keyVk)
    {
        var inputs = new Win32Interop.INPUT[]
        {
            KeyInput(Win32Interop.VkControl, isUp: false),
            KeyInput(keyVk, isUp: false),
            KeyInput(keyVk, isUp: true),
            KeyInput(Win32Interop.VkControl, isUp: true)
        };

        var sent = Win32Interop.SendInput((uint)inputs.Length, inputs, Marshal.SizeOf<Win32Interop.INPUT>());
        if (sent == 0)
        {
            throw new Option1Exception(Option1ErrorKind.ElevatedTargetBlocked);
        }
    }

    private static Win32Interop.INPUT KeyInput(ushort vk, bool isUp) => new()
    {
        type = Win32Interop.InputKeyboard,
        u = new Win32Interop.INPUTUNION
        {
            ki = new Win32Interop.KEYBDINPUT
            {
                wVk = vk,
                wScan = 0,
                dwFlags = isUp ? Win32Interop.KeyeventfKeyUp : 0,
                time = 0,
                dwExtraInfo = 0
            }
        }
    };

    private static FocusedTargetKind InspectFocusedTargetKind()
    {
        try
        {
            var element = AutomationElement.FocusedElement;
            if (element is null)
            {
                return FocusedTargetKind.Editable;
            }

            var current = element.Current;
            var isPassword = current.IsPassword;
            var isEnabled = current.IsEnabled;
            var isFocusable = current.IsKeyboardFocusable;
            var controlTypeName = current.ControlType?.ProgrammaticName?.Replace("ControlType.", "", StringComparison.Ordinal) ?? "";

            var hasValuePattern = element.TryGetCurrentPattern(ValuePattern.Pattern, out var valueObj) && valueObj is ValuePattern;
            bool? isValueReadOnly = valueObj is ValuePattern vp ? vp.Current.IsReadOnly : null;

            var hasTextPattern = element.TryGetCurrentPattern(TextPattern.Pattern, out var textObj) && textObj is TextPattern;
            bool? isTextReadOnly = null;
            if (textObj is TextPattern tp)
            {
                var attrVal = tp.DocumentRange.GetAttributeValue(TextPattern.IsReadOnlyAttribute);
                if (attrVal is bool ro)
                {
                    isTextReadOnly = ro;
                }
            }

            return ReadOnlyClassifier.Classify(new FocusedElementSignals(
                isPassword,
                isValueReadOnly,
                hasValuePattern,
                hasTextPattern,
                isTextReadOnly,
                controlTypeName,
                isFocusable,
                isEnabled));
        }
        catch
        {
            return FocusedTargetKind.Editable;
        }
    }
}

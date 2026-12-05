using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Threading;
using Option1.App.Native;
using Option1.Core;

namespace Option1.App.Services;

internal sealed class ClipboardSnapshot : IClipboardManager
{
    private const int MaxOpenAttempts = 10;
    private const int RetryDelayMs = 15;

    private readonly Dispatcher _dispatcher;

    private sealed record SavedClipboardData(IReadOnlyList<(uint Format, byte[] Bytes)> Entries);

    public ClipboardSnapshot(Dispatcher? dispatcher = null)
    {
        _dispatcher = dispatcher ?? Application.Current.Dispatcher;
    }

    public Task<object?> SnapshotAsync(CancellationToken cancellationToken = default) =>
        RunOnStaAsync(() =>
        {
            if (!TryOpenClipboardWithRetry(cancellationToken))
            {
                return (object?)null;
            }

            try
            {
                var entries = new List<(uint Format, byte[] Bytes)>();
                uint format = 0;
                while ((format = Win32Interop.EnumClipboardFormats(format)) != 0)
                {
                    if (!IsHGlobalFormat(format))
                    {
                        continue;
                    }

                    var handle = Win32Interop.GetClipboardData(format);
                    if (handle == 0)
                    {
                        continue;
                    }

                    var size = (int)Win32Interop.GlobalSize(handle);
                    if (size <= 0 || size > 64 * 1024 * 1024)
                    {
                        continue;
                    }

                    var ptr = Win32Interop.GlobalLock(handle);
                    if (ptr == 0)
                    {
                        continue;
                    }

                    try
                    {
                        var bytes = new byte[size];
                        Marshal.Copy(ptr, bytes, 0, size);
                        entries.Add((format, bytes));
                    }
                    finally
                    {
                        Win32Interop.GlobalUnlock(handle);
                    }
                }

                return (object?)new SavedClipboardData(entries);
            }
            finally
            {
                Win32Interop.CloseClipboard();
            }
        });

    public Task WriteStringAsync(string value, CancellationToken cancellationToken = default) =>
        RunOnStaAsync(() =>
        {
            if (!TryOpenClipboardWithRetry(cancellationToken))
            {
                throw new Option1Exception(Option1ErrorKind.ClipboardBusy);
            }

            try
            {
                Win32Interop.EmptyClipboard();
                var textBytes = System.Text.Encoding.Unicode.GetBytes((value ?? string.Empty) + '\0');
                var hGlobal = AllocateHGlobal(textBytes);
                if (hGlobal == 0)
                {
                    throw new Option1Exception(Option1ErrorKind.ClipboardBusy);
                }

                if (Win32Interop.SetClipboardData(Win32Interop.CfUnicodeText, hGlobal) == 0)
                {
                    Win32Interop.GlobalFree(hGlobal);
                    throw new Option1Exception(Option1ErrorKind.ClipboardBusy);
                }
                return true;
            }
            finally
            {
                Win32Interop.CloseClipboard();
            }
        });

    public Task RestoreAsync(object? snapshot, CancellationToken cancellationToken = default) =>
        RunOnStaAsync(() =>
        {
            if (snapshot is not SavedClipboardData saved)
            {
                return false;
            }

            if (!TryOpenClipboardWithRetry(cancellationToken))
            {
                return false;
            }

            try
            {
                Win32Interop.EmptyClipboard();
                foreach (var (format, bytes) in saved.Entries)
                {
                    var hGlobal = AllocateHGlobal(bytes);
                    if (hGlobal == 0)
                    {
                        continue;
                    }
                    if (Win32Interop.SetClipboardData(format, hGlobal) == 0)
                    {
                        Win32Interop.GlobalFree(hGlobal);
                    }
                }
                return true;
            }
            finally
            {
                Win32Interop.CloseClipboard();
            }
        });

    private Task<T> RunOnStaAsync<T>(Func<T> action)
    {
        if (_dispatcher.CheckAccess())
        {
            return Task.FromResult(action());
        }
        return _dispatcher.InvokeAsync(action).Task;
    }

    private static bool TryOpenClipboardWithRetry(CancellationToken cancellationToken)
    {
        for (var i = 0; i < MaxOpenAttempts; i++)
        {
            if (cancellationToken.IsCancellationRequested)
            {
                return false;
            }
            if (Win32Interop.OpenClipboard(0))
            {
                return true;
            }
            Thread.Sleep(RetryDelayMs);
        }
        return false;
    }

    private static nint AllocateHGlobal(byte[] data)
    {
        var hGlobal = Win32Interop.GlobalAlloc(Win32Interop.GmemMoveable, (nuint)data.Length);
        if (hGlobal == 0)
        {
            return 0;
        }

        var ptr = Win32Interop.GlobalLock(hGlobal);
        if (ptr == 0)
        {
            Win32Interop.GlobalFree(hGlobal);
            return 0;
        }

        try
        {
            Marshal.Copy(data, 0, ptr, data.Length);
        }
        finally
        {
            Win32Interop.GlobalUnlock(hGlobal);
        }
        return hGlobal;
    }

    private static bool IsHGlobalFormat(uint format) =>
        format is not (
            Win32Interop.CfBitmap or
            Win32Interop.CfMetafilePict or
            Win32Interop.CfSylk or
            Win32Interop.CfPalette or
            Win32Interop.CfEnhMetafile or
            Win32Interop.CfOwnerDisplay or
            Win32Interop.CfDspText or
            Win32Interop.CfDspBitmap or
            Win32Interop.CfDspMetafilePict or
            Win32Interop.CfDspEnhMetafile);
}

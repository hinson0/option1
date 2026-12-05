using System.Diagnostics;
using System.IO;
using System.Net.Http;
using System.Reflection;
using Option1.Core;

namespace Option1.App.Services;

public abstract record AppUpdateStatus
{
    private AppUpdateStatus()
    {
    }

    public sealed record Idle : AppUpdateStatus { public static Idle Instance { get; } = new(); }
    public sealed record Checking : AppUpdateStatus { public static Checking Instance { get; } = new(); }
    public sealed record UpToDate(DateTimeOffset CheckedAt) : AppUpdateStatus;
    public sealed record Available(AppReleaseInfo Release) : AppUpdateStatus;
    public sealed record Downloading(AppReleaseInfo Release, double? Progress) : AppUpdateStatus;
    public sealed record Verifying(AppReleaseInfo Release) : AppUpdateStatus;
    public sealed record Installing(AppReleaseInfo Release) : AppUpdateStatus;
    public sealed record Failed(string Message, Uri ReleaseUrl, AppReleaseInfo? RetryRelease) : AppUpdateStatus;

    public AppReleaseInfo? AvailableRelease => this switch
    {
        Available a => a.Release,
        Downloading d => d.Release,
        Verifying v => v.Release,
        Installing i => i.Release,
        Failed f => f.RetryRelease,
        _ => null
    };

    public bool IsBusy => this is Checking or Downloading or Verifying or Installing;
}

internal sealed class AppUpdater : IDisposable
{
    private readonly GitHubReleaseClient _releaseClient;
    private readonly Action<AppUpdateStatus> _onStatusChanged;
    private readonly Action? _onBeforeLaunchInstaller;
    private readonly Action _onRequestShutdown;
    private readonly SynchronizationContext? _uiContext;

    private CancellationTokenSource? _scheduleCts;
    private CancellationTokenSource? _activeCts;
    private DateTimeOffset? _lastAutoAttemptUtc;

    public AppUpdateStatus Status { get; private set; } = AppUpdateStatus.Idle.Instance;

    public AppUpdater(
        Action<AppUpdateStatus> onStatusChanged,
        Action onRequestShutdown,
        Action? onBeforeLaunchInstaller = null,
        GitHubReleaseClient? releaseClient = null)
    {
        _onStatusChanged = onStatusChanged;
        _onRequestShutdown = onRequestShutdown;
        _onBeforeLaunchInstaller = onBeforeLaunchInstaller;
        _releaseClient = releaseClient ?? new GitHubReleaseClient();
        _uiContext = SynchronizationContext.Current;
    }

    public string? CurrentAssemblyVersionString
    {
        get
        {
            var infoVer = Assembly.GetExecutingAssembly()
                .GetCustomAttribute<AssemblyInformationalVersionAttribute>()?
                .InformationalVersion;
            if (!string.IsNullOrWhiteSpace(infoVer))
            {
                var plusIdx = infoVer.IndexOf('+');
                return plusIdx >= 0 ? infoVer[..plusIdx].Trim() : infoVer.Trim();
            }
            var asmVer = Assembly.GetExecutingAssembly().GetName().Version;
            return asmVer is null ? null : $"{asmVer.Major}.{asmVer.Minor}.{asmVer.Build}";
        }
    }

    public SemanticVersion CurrentSemanticVersion =>
        SemanticVersion.TryParse(CurrentAssemblyVersionString) ?? new SemanticVersion(0, 0, 0);

    public string CurrentVersionDisplay =>
        SemanticVersion.TryParse(CurrentAssemblyVersionString)?.DisplayString ?? "dev";

    public void StartScheduledChecks(
        Func<(bool Enabled, DateTimeOffset? LastCheckUtc, DateTimeOffset? LastAttemptUtc)> policyProvider,
        Action<DateTimeOffset> onAutoAttempt,
        Action<DateTimeOffset> onCheckSucceeded)
    {
        StopScheduledChecks();
        var cts = new CancellationTokenSource();
        _scheduleCts = cts;
        var token = cts.Token;

        _ = Task.Run(async () =>
        {
            try
            {
                await Task.Delay(TimeSpan.FromSeconds(5), token).ConfigureAwait(false);
                while (!token.IsCancellationRequested)
                {
                    var policy = policyProvider();
                    var lastAttemptUtc = _lastAutoAttemptUtc;
                    if (lastAttemptUtc is null || policy.LastAttemptUtc > lastAttemptUtc)
                    {
                        lastAttemptUtc = policy.LastAttemptUtc;
                    }
                    if (!Status.IsBusy &&
                        UpdateInstallerPlan.ShouldPerformAutomaticCheck(
                            policy.Enabled, policy.LastCheckUtc, DateTimeOffset.UtcNow, lastAttemptUtc: lastAttemptUtc))
                    {
                        var attemptedAt = DateTimeOffset.UtcNow;
                        _lastAutoAttemptUtc = attemptedAt;
                        onAutoAttempt(attemptedAt);
                        await PerformCheckAsync(userInitiated: false, onCheckSucceeded, token).ConfigureAwait(false);
                    }
                    await Task.Delay(TimeSpan.FromMinutes(30), token).ConfigureAwait(false);
                }
            }
            catch (OperationCanceledException)
            {
            }
        }, token);
    }

    public void StopScheduledChecks()
    {
        try
        {
            _scheduleCts?.Cancel();
            _scheduleCts?.Dispose();
        }
        catch (ObjectDisposedException)
        {
        }
        _scheduleCts = null;
    }

    public void CheckForUpdates(bool userInitiated, Action<DateTimeOffset> onCheckSucceeded)
    {
        if (Status.IsBusy) return;
        _activeCts?.Cancel();
        _activeCts = new CancellationTokenSource();
        var token = _activeCts.Token;
        _ = Task.Run(() => PerformCheckAsync(userInitiated, onCheckSucceeded, token), token);
    }

    public void InstallUpdate(AppReleaseInfo release)
    {
        if (Status.IsBusy) return;

        var eligibility = UpdateInstallerPlan.CheckInstallEligibility(AppContext.BaseDirectory);
        if (eligibility is InstallEligibility.Ineligible ineligible)
        {
            SetStatus(new AppUpdateStatus.Failed(ineligible.Reason, release.HtmlUrl, release));
            return;
        }

        var installDir = ((InstallEligibility.Eligible)eligibility).InstallDirectory;
        _activeCts?.Cancel();
        _activeCts = new CancellationTokenSource();
        var token = _activeCts.Token;
        _ = Task.Run(() => PerformInstallAsync(release, installDir, token), token);
    }

    public void OpenReleasePage(Uri? url = null)
    {
        var target = url ?? _releaseClient.ReleasesPageUri;
        try
        {
            Process.Start(new ProcessStartInfo
            {
                FileName = target.AbsoluteUri,
                UseShellExecute = true
            });
        }
        catch
        {
        }
    }

    private async Task PerformCheckAsync(
        bool userInitiated,
        Action<DateTimeOffset> onCheckSucceeded,
        CancellationToken cancellationToken)
    {
        if (userInitiated)
        {
            SetStatus(AppUpdateStatus.Checking.Instance);
        }

        try
        {
            var result = await _releaseClient.CheckForUpdateAsync(CurrentSemanticVersion, cancellationToken).ConfigureAwait(false);
            if (cancellationToken.IsCancellationRequested) return;

            var checkedAt = DateTimeOffset.UtcNow;
            InvokeOnUi(() => onCheckSucceeded(checkedAt));

            switch (result)
            {
                case UpdateCheckResult.UpToDate:
                    SetStatus(new AppUpdateStatus.UpToDate(checkedAt));
                    break;
                case UpdateCheckResult.UpdateAvailable avail:
                    SetStatus(new AppUpdateStatus.Available(avail.Release));
                    break;
            }
        }
        catch (OperationCanceledException)
        {
        }
        catch (UpdateException ex)
        {
            if (userInitiated && !cancellationToken.IsCancellationRequested)
            {
                SetStatus(new AppUpdateStatus.Failed(ex.UserMessage, _releaseClient.ReleasesPageUri, Status.AvailableRelease));
            }
        }
        catch (Exception ex)
        {
            if (userInitiated && !cancellationToken.IsCancellationRequested)
            {
                SetStatus(new AppUpdateStatus.Failed(ex.Message, _releaseClient.ReleasesPageUri, Status.AvailableRelease));
            }
        }
    }

    private async Task PerformInstallAsync(
        AppReleaseInfo release,
        string installDirectory,
        CancellationToken cancellationToken)
    {
        var workDir = Path.Combine(Path.GetTempPath(), $"option1-update-{Guid.NewGuid():N}");
        var cleanupWorkDir = true;

        try
        {
            Directory.CreateDirectory(workDir);
            var installerPath = Path.Combine(workDir, release.AssetName);

            SetStatus(new AppUpdateStatus.Downloading(release, 0.0));
            await DownloadFileSafelyAsync(
                release.AssetDownloadUrl,
                installerPath,
                progress => SetStatus(new AppUpdateStatus.Downloading(release, progress)),
                cancellationToken).ConfigureAwait(false);

            if (cancellationToken.IsCancellationRequested) return;

            SetStatus(new AppUpdateStatus.Verifying(release));
            var manifest = await _releaseClient.FetchChecksumManifestAsync(release.ChecksumDownloadUrl, cancellationToken)
                .ConfigureAwait(false);
            if (cancellationToken.IsCancellationRequested) return;

            ChecksumVerifier.VerifyFile(installerPath, release.AssetName, manifest);
            if (cancellationToken.IsCancellationRequested) return;

            SetStatus(new AppUpdateStatus.Installing(release));

            // Release singleton mutex, hotkeys, and tray icon BEFORE Inno Setup checks AppMutex
            await InvokeOnUiAndWaitAsync(_onBeforeLaunchInstaller).ConfigureAwait(false);

            var psi = new ProcessStartInfo
            {
                FileName = installerPath,
                UseShellExecute = false,
                WorkingDirectory = workDir
            };
            foreach (var arg in UpdateInstallerPlan.BuildSilentInstallerArguments(installDirectory))
            {
                psi.ArgumentList.Add(arg);
            }

            Process.Start(psi);
            cleanupWorkDir = false; // Setup runs detached from temp dir; Windows temp cleanup or next update removes it
            InvokeOnUi(_onRequestShutdown);
        }
        catch (OperationCanceledException)
        {
        }
        catch (UpdateException ex)
        {
            SetStatus(new AppUpdateStatus.Failed(ex.UserMessage, release.HtmlUrl, release));
        }
        catch (Exception ex)
        {
            SetStatus(new AppUpdateStatus.Failed($"更新失败：{ex.Message}", release.HtmlUrl, release));
        }
        finally
        {
            if (cleanupWorkDir && Directory.Exists(workDir))
            {
                try { Directory.Delete(workDir, recursive: true); } catch { }
            }
        }
    }

    private static async Task DownloadFileSafelyAsync(
        Uri initialUri,
        string destinationPath,
        Action<double?> onProgress,
        CancellationToken cancellationToken)
    {
        if (!GitHubReleaseClient.IsTrustedDownloadUrl(initialUri))
        {
            throw new UpdateException(UpdateErrorKind.UntrustedUrl, initialUri.ToString());
        }

        using var handler = new SocketsHttpHandler
        {
            AllowAutoRedirect = false,
            UseCookies = false
        };
        using var http = new HttpClient(handler) { Timeout = TimeSpan.FromMinutes(5) };

        var currentUri = initialUri;
        HttpResponseMessage? response = null;
        for (var hop = 0; hop < 6; hop++)
        {
            using var request = new HttpRequestMessage(HttpMethod.Get, currentUri);
            request.Headers.TryAddWithoutValidation("User-Agent", "option1-updater");
            response = await http.SendAsync(request, HttpCompletionOption.ResponseHeadersRead, cancellationToken)
                .ConfigureAwait(false);

            var statusCode = (int)response.StatusCode;
            if (statusCode is >= 300 and < 400 && response.Headers.Location is { } location)
            {
                var nextUri = location.IsAbsoluteUri ? location : new Uri(currentUri, location);
                response.Dispose();
                response = null;
                if (!GitHubReleaseClient.IsTrustedDownloadUrl(nextUri))
                {
                    throw new UpdateException(UpdateErrorKind.UntrustedUrl, nextUri.ToString());
                }
                currentUri = nextUri;
                continue;
            }
            break;
        }

        if (response is null)
        {
            throw new UpdateException(UpdateErrorKind.NetworkFailure, "重定向次数过多");
        }

        using (response)
        {
            if (!response.IsSuccessStatusCode)
            {
                throw new UpdateException(UpdateErrorKind.HttpError, statusCode: (int)response.StatusCode);
            }

            var totalBytes = response.Content.Headers.ContentLength;
            await using var remoteStream = await response.Content.ReadAsStreamAsync(cancellationToken).ConfigureAwait(false);
            await using var localStream = new FileStream(destinationPath, FileMode.Create, FileAccess.Write, FileShare.None, 81_920, useAsync: true);

            var buffer = new byte[81_920];
            long received = 0;
            var lastReportedPercent = -1;
            int read;
            while ((read = await remoteStream.ReadAsync(buffer, cancellationToken).ConfigureAwait(false)) > 0)
            {
                await localStream.WriteAsync(buffer.AsMemory(0, read), cancellationToken).ConfigureAwait(false);
                received += read;
                if (totalBytes is > 0)
                {
                    var fraction = Math.Clamp((double)received / totalBytes.Value, 0.0, 1.0);
                    var pct = (int)(fraction * 100);
                    if (pct != lastReportedPercent)
                    {
                        lastReportedPercent = pct;
                        onProgress(fraction);
                    }
                }
                else
                {
                    onProgress(null);
                }
            }
            onProgress(1.0);
        }
    }

    private void SetStatus(AppUpdateStatus next)
    {
        Status = next;
        InvokeOnUi(() => _onStatusChanged(next));
    }

    private void InvokeOnUi(Action action)
    {
        if (_uiContext is not null && SynchronizationContext.Current != _uiContext)
        {
            _uiContext.Post(_ => action(), null);
        }
        else
        {
            action();
        }
    }

    private Task InvokeOnUiAndWaitAsync(Action? action)
    {
        if (action is null)
        {
            return Task.CompletedTask;
        }
        if (_uiContext is null || SynchronizationContext.Current == _uiContext)
        {
            action();
            return Task.CompletedTask;
        }

        var tcs = new TaskCompletionSource(TaskCreationOptions.RunContinuationsAsynchronously);
        _uiContext.Post(_ =>
        {
            try
            {
                action();
                tcs.SetResult();
            }
            catch (Exception ex)
            {
                tcs.SetException(ex);
            }
        }, null);
        return tcs.Task;
    }

    public void Dispose()
    {
        StopScheduledChecks();
        try { _activeCts?.Cancel(); _activeCts?.Dispose(); } catch (ObjectDisposedException) { }
    }
}

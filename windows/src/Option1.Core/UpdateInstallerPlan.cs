namespace Option1.Core;

public abstract record InstallEligibility
{
    private InstallEligibility()
    {
    }

    public sealed record Eligible(string InstallDirectory) : InstallEligibility;
    public sealed record Ineligible(string Reason) : InstallEligibility;
}

public static class UpdateInstallerPlan
{
    public static readonly TimeSpan DefaultCheckInterval = TimeSpan.FromHours(4);

    public static bool ShouldPerformAutomaticCheck(
        bool autoCheckEnabled,
        DateTimeOffset? lastCheckUtc,
        DateTimeOffset now,
        TimeSpan? interval = null,
        DateTimeOffset? lastAttemptUtc = null)
    {
        if (!autoCheckEnabled)
        {
            return false;
        }
        var latest = lastCheckUtc;
        if (latest is null || lastAttemptUtc > latest)
        {
            latest = lastAttemptUtc;
        }
        return latest is null || (now - latest.Value) >= (interval ?? DefaultCheckInterval);
    }

    public static InstallEligibility CheckInstallEligibility(
        string? installDirectory,
        Func<string, bool>? isWritable = null)
    {
        if (string.IsNullOrWhiteSpace(installDirectory))
        {
            return new InstallEligibility.Ineligible("无法定位当前安装目录，请前往 GitHub 手动下载安装");
        }

        var normalized = installDirectory.Trim().TrimEnd('\\', '/');
        var lower = normalized.Replace('/', '\\').ToLowerInvariant();
        if (lower.Contains("\\bin\\debug\\") ||
            lower.Contains("\\bin\\release\\") ||
            lower.EndsWith("\\bin\\debug", StringComparison.Ordinal) ||
            lower.EndsWith("\\bin\\release", StringComparison.Ordinal))
        {
            return new InstallEligibility.Ineligible("当前为开发调试运行模式，暂不支持应用内自动更新");
        }

        var writableCheck = isWritable ?? DefaultIsDirectoryWritable;
        if (!writableCheck(normalized))
        {
            return new InstallEligibility.Ineligible("当前安装目录无写入权限，请前往 GitHub 手动下载更新包");
        }

        return new InstallEligibility.Eligible(normalized);
    }

    public static IReadOnlyList<string> BuildSilentInstallerArguments(string installDirectory)
    {
        var normalized = installDirectory.Trim().TrimEnd('\\', '/');
        return
        [
            "/VERYSILENT",
            "/SUPPRESSMSGBOXES",
            "/NORESTART",
            "/CLOSEAPPLICATIONS",
            $"/DIR={normalized}"
        ];
    }

    private static bool DefaultIsDirectoryWritable(string dirPath)
    {
        try
        {
            if (!Directory.Exists(dirPath))
            {
                return false;
            }
            var probe = Path.Combine(dirPath, $".option1-write-probe-{Guid.NewGuid():N}");
            using (File.Create(probe, 1, FileOptions.DeleteOnClose))
            {
            }
            return true;
        }
        catch
        {
            return false;
        }
    }
}

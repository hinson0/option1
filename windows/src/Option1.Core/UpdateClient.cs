using System.Net;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using System.Text.Json.Serialization;

namespace Option1.Core;

public sealed record AppReleaseInfo(
    SemanticVersion Version,
    string TagName,
    string Title,
    string ReleaseNotes,
    Uri HtmlUrl,
    string AssetName,
    Uri AssetDownloadUrl,
    long? AssetSizeBytes,
    Uri ChecksumDownloadUrl,
    DateTimeOffset? PublishedAt = null);

public abstract record UpdateCheckResult
{
    private UpdateCheckResult()
    {
    }

    public sealed record UpToDate(SemanticVersion CurrentVersion, SemanticVersion LatestVersion) : UpdateCheckResult;
    public sealed record UpdateAvailable(AppReleaseInfo Release) : UpdateCheckResult;
}

public enum UpdateErrorKind
{
    InvalidCurrentVersion,
    RateLimited,
    HttpError,
    NetworkFailure,
    InvalidResponse,
    NoCompatibleRelease,
    MissingAsset,
    UntrustedUrl,
    ChecksumEntryMissing,
    ChecksumMismatch,
    UnsupportedInstallLocation,
    InstallationFailed
}

public sealed class UpdateException : Exception
{
    public UpdateErrorKind Kind { get; }
    public int? StatusCode { get; }
    public string Detail { get; }

    public UpdateException(
        UpdateErrorKind kind,
        string detail = "",
        int? statusCode = null,
        Exception? innerException = null)
        : base(BuildUserMessage(kind, detail, statusCode), innerException)
    {
        Kind = kind;
        StatusCode = statusCode;
        Detail = detail;
    }

    public string UserMessage => BuildUserMessage(Kind, Detail, StatusCode);

    public static string BuildUserMessage(UpdateErrorKind kind, string detail = "", int? statusCode = null) =>
        kind switch
        {
            UpdateErrorKind.InvalidCurrentVersion => $"无法解析当前版本号（{detail}）",
            UpdateErrorKind.RateLimited => "GitHub API 请求达到频率限制，请稍后重试或直接打开 GitHub 发布页",
            UpdateErrorKind.HttpError => $"检查更新失败（HTTP {statusCode ?? 0}）",
            UpdateErrorKind.NetworkFailure => $"网络请求失败：{detail}",
            UpdateErrorKind.InvalidResponse => $"更新数据解析失败：{detail}",
            UpdateErrorKind.NoCompatibleRelease => "暂未找到可用的正式发行版本",
            UpdateErrorKind.MissingAsset => detail,
            UpdateErrorKind.UntrustedUrl => $"已拦截不受信任的下载地址（{detail}）",
            UpdateErrorKind.ChecksumEntryMissing => $"SHA256SUMS.txt 中缺少 {detail} 的校验记录",
            UpdateErrorKind.ChecksumMismatch => "更新包 SHA-256 完整性校验失败，已中止安装",
            UpdateErrorKind.UnsupportedInstallLocation => detail,
            UpdateErrorKind.InstallationFailed => $"安装更新失败：{detail}",
            _ => "更新检查失败"
        };
}

public sealed class GitHubReleaseClient
{
    public const string DefaultRepository = "hinson0/option1";
    public static readonly Uri DefaultReleasesPageUri = new("https://github.com/hinson0/option1/releases/latest");

    private readonly string _repository;
    private readonly HttpClient _httpClient;
    private readonly TimeSpan _timeout;

    public GitHubReleaseClient(
        string repository = DefaultRepository,
        HttpMessageHandler? handler = null,
        TimeSpan? timeout = null)
    {
        _repository = repository;
        _timeout = timeout ?? TimeSpan.FromSeconds(15);
        if (handler is null)
        {
            _httpClient = new HttpClient(new SocketsHttpHandler { UseCookies = false }, disposeHandler: true);
        }
        else
        {
            _httpClient = new HttpClient(handler, disposeHandler: false);
        }
        _httpClient.Timeout = Timeout.InfiniteTimeSpan;
    }

    public Uri ReleasesPageUri =>
        Uri.TryCreate($"https://github.com/{_repository}/releases/latest", UriKind.Absolute, out var uri)
            ? uri
            : DefaultReleasesPageUri;

    public static bool IsTrustedDownloadUrl(Uri? uri)
    {
        if (uri is null || !uri.IsAbsoluteUri)
        {
            return false;
        }
        if (!string.Equals(uri.Scheme, Uri.UriSchemeHttps, StringComparison.OrdinalIgnoreCase) ||
            !string.IsNullOrEmpty(uri.UserInfo))
        {
            return false;
        }
        var host = uri.Host.ToLowerInvariant();
        if (string.IsNullOrEmpty(host))
        {
            return false;
        }
        return host == "github.com"
            || host == "api.github.com"
            || host.EndsWith(".githubusercontent.com", StringComparison.Ordinal);
    }

    public async Task<UpdateCheckResult> CheckForUpdateAsync(
        SemanticVersion currentVersion,
        CancellationToken cancellationToken = default)
    {
        if (!Uri.TryCreate($"https://api.github.com/repos/{_repository}/releases/latest", UriKind.Absolute, out var apiUri))
        {
            throw new UpdateException(UpdateErrorKind.InvalidResponse, $"无效的仓库地址 {_repository}");
        }

        using var request = new HttpRequestMessage(HttpMethod.Get, apiUri);
        request.Headers.TryAddWithoutValidation("Accept", "application/vnd.github+json");
        request.Headers.TryAddWithoutValidation("X-GitHub-Api-Version", "2022-11-28");
        request.Headers.TryAddWithoutValidation("User-Agent", $"option1/{currentVersion}");

        using var timeoutCts = CancellationTokenSource.CreateLinkedTokenSource(cancellationToken);
        timeoutCts.CancelAfter(_timeout);

        HttpResponseMessage response;
        try
        {
            response = await _httpClient.SendAsync(request, HttpCompletionOption.ResponseContentRead, timeoutCts.Token)
                .ConfigureAwait(false);
        }
        catch (OperationCanceledException) when (cancellationToken.IsCancellationRequested)
        {
            throw new OperationCanceledException(cancellationToken);
        }
        catch (Exception ex)
        {
            throw new UpdateException(UpdateErrorKind.NetworkFailure, ex.Message, innerException: ex);
        }

        using (response)
        {
            var code = (int)response.StatusCode;
            if (response.StatusCode == HttpStatusCode.Forbidden)
            {
                if (response.Headers.TryGetValues("X-RateLimit-Remaining", out var values) &&
                    values.Any(v => v == "0"))
                {
                    throw new UpdateException(UpdateErrorKind.RateLimited);
                }
                throw new UpdateException(UpdateErrorKind.HttpError, statusCode: 403);
            }
            if ((int)response.StatusCode == 429)
            {
                throw new UpdateException(UpdateErrorKind.RateLimited);
            }
            if (response.StatusCode == HttpStatusCode.NotFound)
            {
                throw new UpdateException(UpdateErrorKind.NoCompatibleRelease);
            }
            if (!response.IsSuccessStatusCode)
            {
                throw new UpdateException(UpdateErrorKind.HttpError, statusCode: code);
            }

            var body = await response.Content.ReadAsStringAsync(timeoutCts.Token).ConfigureAwait(false);
            GitHubReleaseResponse? release;
            try
            {
                release = JsonSerializer.Deserialize<GitHubReleaseResponse>(body);
            }
            catch (Exception ex)
            {
                throw new UpdateException(UpdateErrorKind.InvalidResponse, ex.Message, innerException: ex);
            }

            if (release is null || string.IsNullOrWhiteSpace(release.TagName))
            {
                throw new UpdateException(UpdateErrorKind.InvalidResponse, "响应缺少 tag_name");
            }
            if (release.Draft || release.Prerelease)
            {
                throw new UpdateException(UpdateErrorKind.NoCompatibleRelease);
            }

            var remoteVersion = SemanticVersion.TryParse(release.TagName)
                ?? throw new UpdateException(UpdateErrorKind.InvalidResponse, $"无法解析远端版本号 {release.TagName}");

            if (remoteVersion <= currentVersion)
            {
                return new UpdateCheckResult.UpToDate(currentVersion, remoteVersion);
            }

            if (!Uri.TryCreate(release.HtmlUrl, UriKind.Absolute, out var htmlUri) || !IsTrustedDownloadUrl(htmlUri))
            {
                throw new UpdateException(UpdateErrorKind.UntrustedUrl, release.HtmlUrl ?? "");
            }

            var assets = release.Assets ?? [];
            var setupAsset = assets.FirstOrDefault(a =>
                    a.Name.StartsWith("option1-v", StringComparison.OrdinalIgnoreCase) &&
                    a.Name.EndsWith("-windows-x64-setup.exe", StringComparison.OrdinalIgnoreCase))
                ?? assets.FirstOrDefault(a =>
                    a.Name.EndsWith("-windows-x64-setup.exe", StringComparison.OrdinalIgnoreCase));

            if (setupAsset is null)
            {
                throw new UpdateException(UpdateErrorKind.MissingAsset, "最新发行版缺少 Windows 安装包 (-windows-x64-setup.exe)");
            }
            if (!Uri.TryCreate(setupAsset.BrowserDownloadUrl, UriKind.Absolute, out var setupUri) || !IsTrustedDownloadUrl(setupUri))
            {
                throw new UpdateException(UpdateErrorKind.UntrustedUrl, setupAsset.BrowserDownloadUrl ?? "");
            }

            var checksumAsset = assets.FirstOrDefault(a =>
                string.Equals(a.Name, "SHA256SUMS.txt", StringComparison.OrdinalIgnoreCase));
            if (checksumAsset is null)
            {
                throw new UpdateException(UpdateErrorKind.MissingAsset, "最新发行版缺少 SHA256SUMS.txt 校验文件");
            }
            if (!Uri.TryCreate(checksumAsset.BrowserDownloadUrl, UriKind.Absolute, out var checksumUri) || !IsTrustedDownloadUrl(checksumUri))
            {
                throw new UpdateException(UpdateErrorKind.UntrustedUrl, checksumAsset.BrowserDownloadUrl ?? "");
            }

            DateTimeOffset? publishedAt = DateTimeOffset.TryParse(release.PublishedAt, out var dt) ? dt : null;
            var title = string.IsNullOrWhiteSpace(release.Name)
                ? $"option1 {remoteVersion.DisplayString}"
                : release.Name.Trim();

            return new UpdateCheckResult.UpdateAvailable(new AppReleaseInfo(
                remoteVersion,
                release.TagName,
                title,
                (release.Body ?? string.Empty).Trim(),
                htmlUri,
                setupAsset.Name,
                setupUri,
                setupAsset.Size,
                checksumUri,
                publishedAt));
        }
    }

    public async Task<string> FetchChecksumManifestAsync(Uri url, CancellationToken cancellationToken = default)
    {
        if (!IsTrustedDownloadUrl(url))
        {
            throw new UpdateException(UpdateErrorKind.UntrustedUrl, url.ToString());
        }

        using var request = new HttpRequestMessage(HttpMethod.Get, url);
        request.Headers.TryAddWithoutValidation("User-Agent", "option1-updater");

        using var timeoutCts = CancellationTokenSource.CreateLinkedTokenSource(cancellationToken);
        timeoutCts.CancelAfter(_timeout);

        HttpResponseMessage response;
        try
        {
            response = await _httpClient.SendAsync(request, HttpCompletionOption.ResponseContentRead, timeoutCts.Token)
                .ConfigureAwait(false);
        }
        catch (OperationCanceledException) when (cancellationToken.IsCancellationRequested)
        {
            throw new OperationCanceledException(cancellationToken);
        }
        catch (Exception ex)
        {
            throw new UpdateException(UpdateErrorKind.NetworkFailure, ex.Message, innerException: ex);
        }

        using (response)
        {
            if (!response.IsSuccessStatusCode)
            {
                throw new UpdateException(UpdateErrorKind.HttpError, statusCode: (int)response.StatusCode);
            }
            return await response.Content.ReadAsStringAsync(timeoutCts.Token).ConfigureAwait(false);
        }
    }

    private sealed record GitHubReleaseResponse(
        [property: JsonPropertyName("tag_name")] string? TagName,
        [property: JsonPropertyName("name")] string? Name,
        [property: JsonPropertyName("body")] string? Body,
        [property: JsonPropertyName("html_url")] string? HtmlUrl,
        [property: JsonPropertyName("draft")] bool Draft,
        [property: JsonPropertyName("prerelease")] bool Prerelease,
        [property: JsonPropertyName("published_at")] string? PublishedAt,
        [property: JsonPropertyName("assets")] List<GitHubReleaseAsset>? Assets);

    private sealed record GitHubReleaseAsset(
        [property: JsonPropertyName("name")] string Name,
        [property: JsonPropertyName("browser_download_url")] string? BrowserDownloadUrl,
        [property: JsonPropertyName("size")] long? Size);
}

public static class ChecksumVerifier
{
    public static string? ExpectedSha256(string fileName, string manifest)
    {
        if (string.IsNullOrWhiteSpace(fileName) || string.IsNullOrWhiteSpace(manifest))
        {
            return null;
        }

        foreach (var rawLine in manifest.Split(['\r', '\n'], StringSplitOptions.RemoveEmptyEntries))
        {
            var line = rawLine.Trim();
            if (line.Length == 0 || line.StartsWith('#'))
            {
                continue;
            }

            var splitIndex = line.IndexOfAny([' ', '\t']);
            if (splitIndex < 0)
            {
                continue;
            }

            var hashPart = line[..splitIndex].ToLowerInvariant();
            if (hashPart.Length != 64 || !hashPart.All(c => (c >= '0' && c <= '9') || (c >= 'a' && c <= 'f')))
            {
                continue;
            }

            var namePart = line[splitIndex..].Trim();
            if (namePart.StartsWith('*'))
            {
                namePart = namePart[1..];
            }
            if (namePart.StartsWith("./", StringComparison.Ordinal) ||
                namePart.StartsWith(".\\", StringComparison.Ordinal))
            {
                namePart = namePart[2..];
            }

            var slashIndex = Math.Max(namePart.LastIndexOf('/'), namePart.LastIndexOf('\\'));
            var baseName = slashIndex >= 0 ? namePart[(slashIndex + 1)..] : namePart;

            if (string.Equals(namePart, fileName, StringComparison.Ordinal) ||
                string.Equals(baseName, fileName, StringComparison.Ordinal))
            {
                return hashPart;
            }
        }

        return null;
    }

    public static string Sha256Hex(byte[] data) =>
        Convert.ToHexStringLower(SHA256.HashData(data));

    public static string Sha256HexOfFile(string filePath)
    {
        using var stream = new FileStream(filePath, FileMode.Open, FileAccess.Read, FileShare.Read, 262_144);
        using var hasher = IncrementalHash.CreateHash(HashAlgorithmName.SHA256);
        var buffer = new byte[262_144];
        int bytesRead;
        while ((bytesRead = stream.Read(buffer, 0, buffer.Length)) > 0)
        {
            hasher.AppendData(buffer, 0, bytesRead);
        }
        return Convert.ToHexStringLower(hasher.GetHashAndReset());
    }

    public static void VerifyFile(string filePath, string fileName, string manifest)
    {
        var expected = ExpectedSha256(fileName, manifest)
            ?? throw new UpdateException(UpdateErrorKind.ChecksumEntryMissing, fileName);

        string actual;
        try
        {
            actual = Sha256HexOfFile(filePath);
        }
        catch (Exception ex)
        {
            throw new UpdateException(UpdateErrorKind.InstallationFailed, $"读取更新包失败：{ex.Message}", innerException: ex);
        }

        if (!string.Equals(actual, expected, StringComparison.OrdinalIgnoreCase))
        {
            throw new UpdateException(UpdateErrorKind.ChecksumMismatch, $"expected={expected}, actual={actual}");
        }
    }
}

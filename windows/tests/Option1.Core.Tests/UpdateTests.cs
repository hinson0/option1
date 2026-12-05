using System.Net;
using System.Text;
using Option1.Core;
using Xunit;

namespace Option1.Core.Tests;

public sealed class UpdateTests : IDisposable
{
    private readonly string _tempDir;

    public UpdateTests()
    {
        _tempDir = Path.Combine(Path.GetTempPath(), $"option1-update-tests-{Guid.NewGuid():N}");
        Directory.CreateDirectory(_tempDir);
    }

    public void Dispose()
    {
        if (Directory.Exists(_tempDir))
        {
            Directory.Delete(_tempDir, recursive: true);
        }
    }

    [Fact]
    public void SemanticVersionParsesAndComparesNumericallyAndAgainstPrerelease()
    {
        var v2_2 = SemanticVersion.TryParse("v2.2.0");
        var v2_10 = SemanticVersion.TryParse("2.10.0");
        var v2_10_beta = SemanticVersion.TryParse("V2.10.0-beta.1+build42");
        var v2_10_beta2 = SemanticVersion.TryParse("2.10.0-beta.2");

        Assert.NotNull(v2_2);
        Assert.NotNull(v2_10);
        Assert.NotNull(v2_10_beta);
        Assert.NotNull(v2_10_beta2);

        Assert.True(v2_10! > v2_2!);
        Assert.True(v2_10 > v2_10_beta!);
        Assert.True(v2_10_beta2! > v2_10_beta);
        Assert.Equal("2.10.0-beta.1", v2_10_beta.ToString());

        Assert.Null(SemanticVersion.TryParse(""));
        Assert.Null(SemanticVersion.TryParse("v2.1-"));
        Assert.Null(SemanticVersion.TryParse("1.2.3.4"));
    }

    [Fact]
    public async Task GitHubReleaseClientMatchesWindowsSetupExeAndRejectsDraftOrUntrustedHost()
    {
        var releaseJson = """
            {
              "tag_name": "v2.2.0",
              "name": "option1 v2.2.0",
              "body": "- Windows support",
              "html_url": "https://github.com/hinson0/option1/releases/tag/v2.2.0",
              "draft": false,
              "prerelease": false,
              "published_at": "2026-12-05T10:00:00Z",
              "assets": [
                {
                  "name": "option1-v2.2.0-macos-universal.zip",
                  "browser_download_url": "https://github.com/hinson0/option1/releases/download/v2.2.0/option1-v2.2.0-macos-universal.zip",
                  "size": 123456
                },
                {
                  "name": "option1-v2.2.0-windows-x64-setup.exe",
                  "browser_download_url": "https://github.com/hinson0/option1/releases/download/v2.2.0/option1-v2.2.0-windows-x64-setup.exe",
                  "size": 31457280
                },
                {
                  "name": "SHA256SUMS.txt",
                  "browser_download_url": "https://objects.githubusercontent.com/checksums/SHA256SUMS.txt",
                  "size": 256
                }
              ]
            }
            """;

        var client = new GitHubReleaseClient(
            handler: new TranslationClientTests.StubHttpMessageHandler((_, _) =>
                new HttpResponseMessage(HttpStatusCode.OK)
                {
                    Content = new StringContent(releaseJson, Encoding.UTF8, "application/json")
                }));

        var available = await client.CheckForUpdateAsync(new SemanticVersion(2, 1, 0));
        var update = Assert.IsType<UpdateCheckResult.UpdateAvailable>(available);
        Assert.Equal("option1-v2.2.0-windows-x64-setup.exe", update.Release.AssetName);
        Assert.Equal(31457280, update.Release.AssetSizeBytes);

        var upToDate = await client.CheckForUpdateAsync(new SemanticVersion(2, 2, 0));
        Assert.IsType<UpdateCheckResult.UpToDate>(upToDate);

        // Untrusted asset host rejected
        var evilJson = releaseJson.Replace("https://github.com/hinson0/option1/releases/download/v2.2.0/option1-v2.2.0-windows-x64-setup.exe", "https://evil.example.com/setup.exe");
        var evilClient = new GitHubReleaseClient(
            handler: new TranslationClientTests.StubHttpMessageHandler((_, _) =>
                new HttpResponseMessage(HttpStatusCode.OK)
                {
                    Content = new StringContent(evilJson, Encoding.UTF8, "application/json")
                }));
        var evilEx = await Assert.ThrowsAsync<UpdateException>(() => evilClient.CheckForUpdateAsync(new SemanticVersion(2, 1, 0)));
        Assert.Equal(UpdateErrorKind.UntrustedUrl, evilEx.Kind);

        // Rate limited 403
        var rateLimitedClient = new GitHubReleaseClient(
            handler: new TranslationClientTests.StubHttpMessageHandler((_, _) =>
            {
                var resp = new HttpResponseMessage(HttpStatusCode.Forbidden);
                resp.Headers.TryAddWithoutValidation("X-RateLimit-Remaining", "0");
                return resp;
            }));
        var rateEx = await Assert.ThrowsAsync<UpdateException>(() => rateLimitedClient.CheckForUpdateAsync(new SemanticVersion(2, 1, 0)));
        Assert.Equal(UpdateErrorKind.RateLimited, rateEx.Kind);
    }

    [Fact]
    public void ChecksumVerifierVerifiesValidFileAndDetectsTamperingOrMissingEntry()
    {
        var payload = Encoding.UTF8.GetBytes("installer-binary-payload-v2.2.0");
        var filePath = Path.Combine(_tempDir, "option1-v2.2.0-windows-x64-setup.exe");
        File.WriteAllBytes(filePath, payload);

        var hash = ChecksumVerifier.Sha256Hex(payload);
        var manifest = $"""
            0000000000000000000000000000000000000000000000000000000000000000  option1-v2.2.0-macos-universal.zip
            {hash} *./option1-v2.2.0-windows-x64-setup.exe
            """;

        ChecksumVerifier.VerifyFile(filePath, "option1-v2.2.0-windows-x64-setup.exe", manifest);

        // Missing entry
        var missingEx = Assert.Throws<UpdateException>(() =>
            ChecksumVerifier.VerifyFile(filePath, "other.exe", manifest));
        Assert.Equal(UpdateErrorKind.ChecksumEntryMissing, missingEx.Kind);

        // Tamper file
        payload[0] ^= 0xFF;
        File.WriteAllBytes(filePath, payload);
        var mismatchEx = Assert.Throws<UpdateException>(() =>
            ChecksumVerifier.VerifyFile(filePath, "option1-v2.2.0-windows-x64-setup.exe", manifest));
        Assert.Equal(UpdateErrorKind.ChecksumMismatch, mismatchEx.Kind);
    }

    [Fact]
    public void AutomaticCheckThrottleUsesLatestTimestamp()
    {
        var now = DateTimeOffset.Parse("2026-12-05T12:00:00Z");
        var justUnderFourHours = now.AddMinutes(-239);
        var exactlyFourHours = now.AddHours(-4);
        var older = now.AddHours(-5);
        DateTimeOffset?[] lastChecks = [null, older];

        foreach (var lastCheckUtc in lastChecks)
        {
            Assert.False(UpdateInstallerPlan.ShouldPerformAutomaticCheck(
                true, lastCheckUtc, now, lastAttemptUtc: justUnderFourHours));
            Assert.True(UpdateInstallerPlan.ShouldPerformAutomaticCheck(
                true, lastCheckUtc, now, lastAttemptUtc: exactlyFourHours));
        }

        Assert.False(UpdateInstallerPlan.ShouldPerformAutomaticCheck(
            true, justUnderFourHours, now, lastAttemptUtc: older));
        Assert.True(UpdateInstallerPlan.ShouldPerformAutomaticCheck(
            true, exactlyFourHours, now, lastAttemptUtc: older));
    }

    [Fact]
    public void UpdateInstallerPlanEnforcesThrottleEligibilityAndSilentArgs()
    {
        var now = DateTimeOffset.Parse("2026-12-05T12:00:00Z");
        Assert.Equal(TimeSpan.FromHours(4), UpdateInstallerPlan.DefaultCheckInterval);
        Assert.False(UpdateInstallerPlan.ShouldPerformAutomaticCheck(false, null, now));
        Assert.True(UpdateInstallerPlan.ShouldPerformAutomaticCheck(true, null, now));
        Assert.False(UpdateInstallerPlan.ShouldPerformAutomaticCheck(true, now - new TimeSpan(3, 59, 0), now));
        Assert.True(UpdateInstallerPlan.ShouldPerformAutomaticCheck(true, now.AddHours(-4), now));

        Assert.IsType<InstallEligibility.Ineligible>(
            UpdateInstallerPlan.CheckInstallEligibility(@"C:\repo\windows\src\Option1.App\bin\Release\net10.0-windows\win-x64"));
        Assert.IsType<InstallEligibility.Ineligible>(
            UpdateInstallerPlan.CheckInstallEligibility(@"C:\Program Files\option1", _ => false));

        var eligible = Assert.IsType<InstallEligibility.Eligible>(
            UpdateInstallerPlan.CheckInstallEligibility(@"C:\Users\yzb\AppData\Local\Programs\option1\", _ => true));
        Assert.Equal(@"C:\Users\yzb\AppData\Local\Programs\option1", eligible.InstallDirectory);

        var args = UpdateInstallerPlan.BuildSilentInstallerArguments(eligible.InstallDirectory);
        Assert.Contains("/VERYSILENT", args);
        Assert.Contains("/SUPPRESSMSGBOXES", args);
        Assert.Contains("/NORESTART", args);
        Assert.Contains("/CLOSEAPPLICATIONS", args);
        Assert.DoesNotContain("/RESTARTAPPLICATIONS", args);
        Assert.Contains(@"/DIR=C:\Users\yzb\AppData\Local\Programs\option1", args);
    }
}

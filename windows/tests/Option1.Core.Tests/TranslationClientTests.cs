using System.Net;
using System.Text;
using System.Text.Json;
using Option1.Core;
using Xunit;

namespace Option1.Core.Tests;

public sealed class TranslationClientTests
{
    [Theory]
    [InlineData("https://api.deepseek.com/v1", "https://api.deepseek.com/v1/chat/completions")]
    [InlineData("https://api.deepseek.com", "https://api.deepseek.com/v1/chat/completions")]
    [InlineData("https://example.com/proxy", "https://example.com/proxy/v1/chat/completions")]
    [InlineData("https://example.com/v1/chat/completions", "https://example.com/v1/chat/completions")]
    [InlineData("http://localhost:11434/v1", "http://localhost:11434/v1/chat/completions")]
    [InlineData("http://127.0.0.1:8080", "http://127.0.0.1:8080/v1/chat/completions")]
    public void EndpointUrlNormalizesPaths(string input, string expected)
    {
        Assert.Equal(expected, TranslationClient.EndpointUrl(input).AbsoluteUri);
    }

    [Theory]
    [InlineData("")]
    [InlineData("http://api.deepseek.com/v1")]
    [InlineData("https://user:pass@api.deepseek.com/v1")]
    [InlineData("ftp://api.deepseek.com/v1")]
    public void EndpointUrlRejectsUnsafeOrInvalidUrls(string input)
    {
        var ex = Assert.Throws<Option1Exception>(() => TranslationClient.EndpointUrl(input));
        Assert.Equal(Option1ErrorKind.NetworkFailure, ex.Kind);
    }

    [Fact]
    public void CleanTranslationOutputStripsAddedQuotesButPreservesOriginalQuotes()
    {
        Assert.Equal("Hello world", TranslationClient.CleanTranslationOutput("  \"Hello world\"  ", "你好世界"));
        Assert.Equal("Hello world", TranslationClient.CleanTranslationOutput("“Hello world”", "你好世界"));
        Assert.Equal("\"Hello world\"", TranslationClient.CleanTranslationOutput("\"Hello world\"", "\"你好世界\""));
    }

    [Fact]
    public async Task TranslateAsyncSendsExpectedRequestAndCleansOutput()
    {
        string? capturedBody = null;
        string? capturedAuth = null;

        var handler = new StubHttpMessageHandler((req, _) =>
        {
            capturedAuth = req.Headers.Authorization?.ToString();
            capturedBody = req.Content!.ReadAsStringAsync().GetAwaiter().GetResult();
            return new HttpResponseMessage(HttpStatusCode.OK)
            {
                Content = new StringContent("""{"choices":[{"message":{"content":"\"Sounds good\""}}]}""", Encoding.UTF8, "application/json")
            };
        });

        var client = new TranslationClient(handler);
        var cfg = new ApiConfig("sk-123", "https://api.deepseek.com/v1", "deepseek-chat");
        var result = await client.TranslateAsync("听起来不错", new TranslationMode.Colloquial(), TranslationDirection.Auto, cfg);

        Assert.Equal("Sounds good", result);
        Assert.Equal("Bearer sk-123", capturedAuth);
        Assert.NotNull(capturedBody);

        using var doc = JsonDocument.Parse(capturedBody!);
        Assert.Equal("deepseek-chat", doc.RootElement.GetProperty("model").GetString());
        Assert.Equal(0.6, doc.RootElement.GetProperty("temperature").GetDouble(), 3);
        Assert.False(doc.RootElement.GetProperty("stream").GetBoolean());
    }

    [Fact]
    public async Task TranslateAsyncThrowsStructuredErrorsForMissingKeyHttpErrorAndInvalidJson()
    {
        var client = new TranslationClient(new StubHttpMessageHandler((_, _) =>
            new HttpResponseMessage(HttpStatusCode.Unauthorized)
            {
                Content = new StringContent("""{"error":{"message":"Invalid API key"}}""", Encoding.UTF8, "application/json")
            }),
            environment: new Dictionary<string, string>());

        await Assert.ThrowsAsync<Option1Exception>(() =>
            client.TranslateAsync("hi", new TranslationMode.Colloquial(), TranslationDirection.Auto, ApiConfig.Default));

        var cfg = new ApiConfig("sk-test", ApiConfig.DefaultBaseUrl, ApiConfig.DefaultModel);
        var apiEx = await Assert.ThrowsAsync<Option1Exception>(() =>
            client.TranslateAsync("hi", new TranslationMode.Persona("书面", "Formal"), TranslationDirection.ToEnglish, cfg));
        Assert.Equal(Option1ErrorKind.ApiError, apiEx.Kind);
        Assert.Equal(401, apiEx.StatusCode);
        Assert.Equal("Invalid API key", apiEx.Detail);

        var badJsonClient = new TranslationClient(new StubHttpMessageHandler((_, _) =>
            new HttpResponseMessage(HttpStatusCode.OK)
            {
                Content = new StringContent("not-json", Encoding.UTF8, "text/plain")
            }));
        var invalidEx = await Assert.ThrowsAsync<Option1Exception>(() =>
            badJsonClient.TranslateAsync("hi", new TranslationMode.Colloquial(), TranslationDirection.Auto, cfg));
        Assert.Equal(Option1ErrorKind.InvalidResponse, invalidEx.Kind);
    }

    internal sealed class StubHttpMessageHandler : HttpMessageHandler
    {
        private readonly Func<HttpRequestMessage, CancellationToken, HttpResponseMessage> _responder;

        public StubHttpMessageHandler(Func<HttpRequestMessage, CancellationToken, HttpResponseMessage> responder)
        {
            _responder = responder;
        }

        protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancellationToken)
        {
            cancellationToken.ThrowIfCancellationRequested();
            return Task.FromResult(_responder(request, cancellationToken));
        }
    }
}

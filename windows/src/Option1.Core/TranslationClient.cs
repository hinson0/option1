using System.Net;
using System.Net.Http.Headers;
using System.Text;
using System.Text.Json;
using System.Text.Json.Serialization;

namespace Option1.Core;

public interface ITranslator
{
    Task<string> TranslateAsync(
        string text,
        TranslationMode mode,
        TranslationDirection direction,
        TranslationLanguage nativeLanguage,
        ResolvedTargetLanguage targetLanguage,
        ApiConfig config,
        CancellationToken cancellationToken = default);
}

public static class TranslatorExtensions
{
    public static Task<string> TranslateAsync(
        this ITranslator translator,
        string text,
        TranslationMode mode,
        TranslationDirection direction,
        ApiConfig config,
        CancellationToken cancellationToken = default) =>
        translator.TranslateAsync(
            text,
            mode,
            direction,
            TranslationLanguage.SimplifiedChinese,
            ResolvedTargetLanguage.English,
            config,
            cancellationToken);

    public static Task<string> TranslateAsync(
        this ITranslator translator,
        string text,
        TranslationMode mode,
        ApiConfig config,
        CancellationToken cancellationToken = default) =>
        translator.TranslateAsync(
            text,
            mode,
            TranslationDirection.ToTarget,
            TranslationLanguage.SimplifiedChinese,
            ResolvedTargetLanguage.English,
            config,
            cancellationToken);
}

public sealed class TranslationClient : ITranslator
{
    private readonly HttpClient _httpClient;
    private readonly bool _ownsHttpClient;
    private readonly IReadOnlyDictionary<string, string>? _environment;
    private readonly TimeSpan _timeout;

    public TranslationClient(
        HttpMessageHandler? handler = null,
        IReadOnlyDictionary<string, string>? environment = null,
        TimeSpan? timeout = null)
    {
        _timeout = timeout ?? TimeSpan.FromSeconds(15);
        _environment = environment;

        if (handler is null)
        {
            var socketsHandler = new SocketsHttpHandler
            {
                UseCookies = false
            };
            _httpClient = new HttpClient(socketsHandler, disposeHandler: true);
            _ownsHttpClient = true;
        }
        else
        {
            _httpClient = new HttpClient(handler, disposeHandler: false);
            _ownsHttpClient = false;
        }
        _httpClient.Timeout = Timeout.InfiniteTimeSpan;
    }

    public static Uri EndpointUrl(string rawBaseUrl)
    {
        var trimmed = (rawBaseUrl ?? string.Empty).Trim();
        if (string.IsNullOrEmpty(trimmed) ||
            !Uri.TryCreate(trimmed, UriKind.Absolute, out var uri) ||
            string.IsNullOrEmpty(uri.Host) ||
            !string.IsNullOrEmpty(uri.UserInfo))
        {
            throw new Option1Exception(Option1ErrorKind.NetworkFailure, "无效的 Base URL");
        }

        var scheme = uri.Scheme.ToLowerInvariant();
        var host = uri.Host.ToLowerInvariant();
        var isLoopback = host is "localhost" or "127.0.0.1" or "::1" or "[::1]";

        if (!(scheme == "https" || (scheme == "http" && isLoopback)))
        {
            throw new Option1Exception(Option1ErrorKind.NetworkFailure, "Base URL 仅支持 HTTPS（本地地址允许 HTTP）");
        }

        var cleanPath = uri.AbsolutePath.Trim('/');
        string normalizedPath;
        if (cleanPath.EndsWith("chat/completions", StringComparison.Ordinal))
        {
            normalizedPath = "/" + cleanPath;
        }
        else if (cleanPath.EndsWith("v1", StringComparison.Ordinal))
        {
            normalizedPath = "/" + cleanPath + "/chat/completions";
        }
        else if (string.IsNullOrEmpty(cleanPath))
        {
            normalizedPath = "/v1/chat/completions";
        }
        else
        {
            normalizedPath = "/" + cleanPath + "/v1/chat/completions";
        }

        var builder = new UriBuilder(uri)
        {
            Path = normalizedPath,
            Query = string.Empty,
            Fragment = string.Empty
        };
        return builder.Uri;
    }

    public static string CleanTranslationOutput(string raw, string originalInput)
    {
        var result = (raw ?? string.Empty).Trim();
        var trimmedInput = (originalInput ?? string.Empty).Trim();

        ReadOnlySpan<(string Open, string Close)> quotePairs =
        [
            ("\"", "\""),
            ("“", "”")
        ];

        foreach (var (open, close) in quotePairs)
        {
            var inputWrapped = trimmedInput.StartsWith(open, StringComparison.Ordinal) &&
                               trimmedInput.EndsWith(close, StringComparison.Ordinal);
            if (!inputWrapped &&
                result.Length >= open.Length + close.Length &&
                result.StartsWith(open, StringComparison.Ordinal) &&
                result.EndsWith(close, StringComparison.Ordinal))
            {
                result = result[open.Length..^close.Length].Trim();
            }
        }

        return result;
    }

    public async Task<string> TranslateAsync(
        string text,
        TranslationMode mode,
        TranslationDirection direction,
        TranslationLanguage nativeLanguage,
        ResolvedTargetLanguage targetLanguage,
        ApiConfig config,
        CancellationToken cancellationToken = default)
    {
        var apiKey = config.ResolveApiKey(_environment);
        if (string.IsNullOrEmpty(apiKey))
        {
            throw new Option1Exception(Option1ErrorKind.MissingApiKey);
        }

        var endpoint = EndpointUrl(config.BaseUrl);
        var trimmedModel = (config.Model ?? string.Empty).Trim();
        var effectiveModel = string.IsNullOrEmpty(trimmedModel) ? ApiConfig.DefaultModel : trimmedModel;

        var temperature = mode switch
        {
            TranslationMode.Colloquial => 0.6,
            TranslationMode.Persona => 0.3,
            _ => 0.3
        };

        var payload = new ChatCompletionRequest(
            effectiveModel,
            PromptBuilder.BuildMessages(text, mode, direction, nativeLanguage, targetLanguage),
            temperature,
            false);

        using var request = new HttpRequestMessage(HttpMethod.Post, endpoint);
        request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", apiKey);
        request.Content = new StringContent(
            JsonSerializer.Serialize(payload),
            Encoding.UTF8,
            "application/json");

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
        catch (OperationCanceledException ex)
        {
            throw new Option1Exception(Option1ErrorKind.NetworkFailure, "请求超时", innerException: ex);
        }
        catch (HttpRequestException ex)
        {
            throw new Option1Exception(Option1ErrorKind.NetworkFailure, ex.Message, innerException: ex);
        }

        using (response)
        {
            var body = await response.Content.ReadAsStringAsync(timeoutCts.Token).ConfigureAwait(false);
            if (!response.IsSuccessStatusCode)
            {
                var statusCode = (int)response.StatusCode;
                var message = ExtractErrorMessage(body) ?? response.ReasonPhrase ?? $"HTTP {statusCode}";
                throw new Option1Exception(Option1ErrorKind.ApiError, message, statusCode);
            }

            string? content = null;
            try
            {
                var decoded = JsonSerializer.Deserialize<ChatCompletionResponse>(body);
                content = decoded?.Choices?.FirstOrDefault()?.Message?.Content;
            }
            catch
            {
                throw new Option1Exception(Option1ErrorKind.InvalidResponse);
            }

            if (content is null)
            {
                throw new Option1Exception(Option1ErrorKind.InvalidResponse);
            }

            var cleaned = CleanTranslationOutput(content, text);
            if (string.IsNullOrEmpty(cleaned))
            {
                throw new Option1Exception(Option1ErrorKind.InvalidResponse);
            }
            return cleaned;
        }
    }

    private static string? ExtractErrorMessage(string body)
    {
        const int limit = 512;
        if (string.IsNullOrWhiteSpace(body))
        {
            return null;
        }
        try
        {
            var envelope = JsonSerializer.Deserialize<ApiErrorEnvelope>(body);
            if (!string.IsNullOrWhiteSpace(envelope?.Error?.Message))
            {
                var msg = envelope.Error.Message;
                return msg.Length <= limit ? msg : msg[..limit];
            }
        }
        catch
        {
            // Fall through to raw body truncation
        }

        var trimmed = body.Trim();
        return trimmed.Length <= limit ? trimmed : trimmed[..limit];
    }

    internal bool OwnsHttpClient => _ownsHttpClient;

    private sealed record ChatCompletionRequest(
        [property: JsonPropertyName("model")] string Model,
        [property: JsonPropertyName("messages")] IReadOnlyList<PromptMessage> Messages,
        [property: JsonPropertyName("temperature")] double Temperature,
        [property: JsonPropertyName("stream")] bool Stream);

    private sealed record ChatCompletionResponse(
        [property: JsonPropertyName("choices")] List<Choice>? Choices);

    private sealed record Choice(
        [property: JsonPropertyName("message")] MessageContent? Message);

    private sealed record MessageContent(
        [property: JsonPropertyName("content")] string? Content);

    private sealed record ApiErrorEnvelope(
        [property: JsonPropertyName("error")] ErrorDetail? Error);

    private sealed record ErrorDetail(
        [property: JsonPropertyName("message")] string? Message);
}

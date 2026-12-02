import Foundation

public protocol HTTPTransport: Sendable {
    func data(for request: URLRequest) async throws -> (Data, URLResponse)
}

public struct URLSessionTransport: HTTPTransport {
    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        try await session.data(for: request)
    }
}

public protocol Translator: Sendable {
    func translate(_ text: String, mode: TranslationMode, config: APIConfig) async throws -> String
}

public final class TranslationClient: Translator, Sendable {
    private let transport: any HTTPTransport
    private let environment: [String: String]?
    private let timeoutInterval: TimeInterval

    public init(
        transport: any HTTPTransport = URLSessionTransport(),
        environment: [String: String]? = nil,
        timeoutInterval: TimeInterval = 15
    ) {
        self.transport = transport
        self.environment = environment
        self.timeoutInterval = timeoutInterval
    }

    public static func endpointURL(from rawBaseURL: String) throws -> URL {
        let trimmed = rawBaseURL.trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard !trimmed.isEmpty else {
            throw Smart1Error.networkFailure("无效的 Base URL")
        }

        let finalString: String
        if trimmed.hasSuffix("/chat/completions") {
            finalString = trimmed
        } else if trimmed.hasSuffix("/v1") {
            finalString = "\(trimmed)/chat/completions"
        } else {
            finalString = "\(trimmed)/v1/chat/completions"
        }

        guard let url = URL(string: finalString), url.scheme != nil, url.host != nil else {
            throw Smart1Error.networkFailure("无效的 Base URL")
        }
        return url
    }

    public static func cleanTranslationOutput(_ raw: String, originalInput: String) -> String {
        var result = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedInput = originalInput.trimmingCharacters(in: .whitespacesAndNewlines)

        let quotePairs: [(String, String)] = [("\"", "\""), ("“", "”")]
        for (open, close) in quotePairs {
            let inputWrapped = trimmedInput.hasPrefix(open) && trimmedInput.hasSuffix(close)
            if !inputWrapped,
               result.count >= 2,
               result.hasPrefix(open),
               result.hasSuffix(close) {
                result = String(result.dropFirst(open.count).dropLast(close.count))
                    .trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        return result
    }

    public func translate(_ text: String, mode: TranslationMode, config: APIConfig) async throws -> String {
        let env = environment ?? ProcessInfo.processInfo.environment
        let apiKey = config.resolvedAPIKey(environment: env)
        guard !apiKey.isEmpty else {
            throw Smart1Error.missingAPIKey
        }

        let url = try Self.endpointURL(from: config.baseURL)
        let model = config.model.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveModel = model.isEmpty ? APIConfig.defaultModel : model

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = timeoutInterval
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")

        let temperature: Double = switch mode {
        case .colloquial: 0.6
        case .persona: 0.3
        }

        let payload = ChatCompletionRequest(
            model: effectiveModel,
            messages: PromptBuilder.buildMessages(for: text, mode: mode),
            temperature: temperature,
            stream: false
        )
        request.httpBody = try JSONEncoder().encode(payload)

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await transport.data(for: request)
        } catch is CancellationError {
            throw CancellationError()
        } catch let urlError as URLError where urlError.code == .cancelled {
            throw CancellationError()
        } catch {
            throw Smart1Error.networkFailure(error.localizedDescription)
        }

        guard let httpResponse = response as? HTTPURLResponse else {
            throw Smart1Error.invalidResponse
        }

        guard (200...299).contains(httpResponse.statusCode) else {
            let message = Self.extractErrorMessage(from: data) ?? HTTPURLResponse.localizedString(forStatusCode: httpResponse.statusCode)
            throw Smart1Error.apiError(statusCode: httpResponse.statusCode, message: message)
        }

        guard let decoded = try? JSONDecoder().decode(ChatCompletionResponse.self, from: data),
              let content = decoded.choices.first?.message.content else {
            throw Smart1Error.invalidResponse
        }

        let cleaned = Self.cleanTranslationOutput(content, originalInput: text)
        guard !cleaned.isEmpty else {
            throw Smart1Error.invalidResponse
        }
        return cleaned
    }

    private static func extractErrorMessage(from data: Data) -> String? {
        if let decoded = try? JSONDecoder().decode(APIErrorEnvelope.self, from: data),
           let message = decoded.error?.message,
           !message.isEmpty {
            return message
        }
        if let text = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
           !text.isEmpty {
            return text
        }
        return nil
    }
}

private struct ChatCompletionRequest: Encodable {
    let model: String
    let messages: [PromptMessage]
    let temperature: Double
    let stream: Bool
}

private struct ChatCompletionResponse: Decodable {
    struct Choice: Decodable {
        struct Message: Decodable {
            let content: String?
        }
        let message: Message
    }
    let choices: [Choice]
}

private struct APIErrorEnvelope: Decodable {
    struct Detail: Decodable {
        let message: String?
    }
    let error: Detail?
}

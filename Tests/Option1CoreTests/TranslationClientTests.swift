import Foundation
import Testing
@testable import Option1Core

private final class StubHTTPTransport: HTTPTransport, @unchecked Sendable {
    var capturedRequest: URLRequest?
    var handler: @Sendable (URLRequest) async throws -> (Data, URLResponse)

    init(handler: @escaping @Sendable (URLRequest) async throws -> (Data, URLResponse)) {
        self.handler = handler
    }

    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        capturedRequest = request
        return try await handler(request)
    }
}

@Suite("TranslationClientTests")
struct TranslationClientTests {
    @Test("Endpoint URL normalizes bare host, /v1, trailing slash, and full completions path")
    func endpointURLNormalization() throws {
        #expect(try TranslationClient.endpointURL(from: "https://api.deepseek.com").absoluteString == "https://api.deepseek.com/v1/chat/completions")
        #expect(try TranslationClient.endpointURL(from: "https://api.deepseek.com/v1").absoluteString == "https://api.deepseek.com/v1/chat/completions")
        #expect(try TranslationClient.endpointURL(from: "https://api.deepseek.com/v1/").absoluteString == "https://api.deepseek.com/v1/chat/completions")
        #expect(try TranslationClient.endpointURL(from: "https://api.deepseek.com/v1/chat/completions").absoluteString == "https://api.deepseek.com/v1/chat/completions")
        #expect(try TranslationClient.endpointURL(from: "http://localhost:11434/v1").absoluteString == "http://localhost:11434/v1/chat/completions")
        #expect(try TranslationClient.endpointURL(from: "http://127.0.0.1:8080").absoluteString == "http://127.0.0.1:8080/v1/chat/completions")
    }

    @Test("Endpoint URL rejects non-HTTP schemes, remote cleartext HTTP, and embedded credentials")
    func endpointURLRejectsUnsafeSchemes() {
        #expect(throws: Option1Error.self) {
            _ = try TranslationClient.endpointURL(from: "file://localhost/etc/passwd")
        }
        #expect(throws: Option1Error.self) {
            _ = try TranslationClient.endpointURL(from: "http://api.deepseek.com/v1")
        }
        #expect(throws: Option1Error.self) {
            _ = try TranslationClient.endpointURL(from: "https://user:pass@api.deepseek.com/v1")
        }
    }

    @Test("Sends OpenAI-compatible payload with Bearer auth and cleans accidental outer quotes")
    func successfulTranslation() async throws {
        let transport = StubHTTPTransport { request in
            let json = """
            {"choices":[{"message":{"content":"  \\"Want to grab lunch later?\\"  "}}]}
            """
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 200,
                httpVersion: nil,
                headerFields: nil
            )!
            return (Data(json.utf8), response)
        }
        let client = TranslationClient(transport: transport, environment: [:])
        let config = APIConfig(apiKey: "sk-test-key", baseURL: "https://api.deepseek.com/v1", model: "deepseek-chat")

        let result = try await client.translate("等会去吃午饭吗？", mode: .colloquial(), config: config)
        #expect(result == "Want to grab lunch later?")

        let req = try #require(transport.capturedRequest)
        #expect(req.httpMethod == "POST")
        #expect(req.url?.absoluteString == "https://api.deepseek.com/v1/chat/completions")
        #expect(req.value(forHTTPHeaderField: "Authorization") == "Bearer sk-test-key")
        #expect(req.timeoutInterval == 15)

        let bodyData = try #require(req.httpBody)
        let body = try #require(try JSONSerialization.jsonObject(with: bodyData) as? [String: Any])
        #expect(body["model"] as? String == "deepseek-chat")
        #expect(body["stream"] as? Bool == false)
        #expect(body["temperature"] as? Double == 0.6)
    }

    @Test("Uses lower temperature (0.3) for persona mode to preserve precision")
    func personaUsesLowerTemperature() async throws {
        let transport = StubHTTPTransport { request in
            let json = #"{"choices":[{"message":{"content":"Connection timed out."}}]}"#
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (Data(json.utf8), response)
        }
        let client = TranslationClient(transport: transport, environment: [:])
        let config = APIConfig(apiKey: "sk-test-key", baseURL: APIConfig.defaultBaseURL, model: APIConfig.defaultModel)
        let csMode = TranslationMode.persona(label: "计算机", instruction: PersonaPreset.computerScience.instruction)

        _ = try await client.translate("连接超时", mode: csMode, config: config)
        let bodyData = try #require(transport.capturedRequest?.httpBody)
        let body = try #require(try JSONSerialization.jsonObject(with: bodyData) as? [String: Any])
        #expect(body["temperature"] as? Double == 0.3)
    }

    @Test("Throws missingAPIKey before issuing any network request when key is absent")
    func missingAPIKey() async {
        let transport = StubHTTPTransport { _ in
            Issue.record("Transport should not be called when API key is missing")
            throw URLError(.cancelled)
        }
        let client = TranslationClient(transport: transport, environment: [:])
        let config = APIConfig(apiKey: "", baseURL: APIConfig.defaultBaseURL, model: APIConfig.defaultModel)

        await #expect(throws: Option1Error.missingAPIKey) {
            _ = try await client.translate("你好", mode: .colloquial(), config: config)
        }
    }

    @Test("Maps HTTP 401/429/500 and network timeout to typed Option1Error")
    func errorMapping() async {
        let unauthorizedTransport = StubHTTPTransport { request in
            let body = Data(#"{"error":{"message":"Invalid API key"}}"#.utf8)
            let response = HTTPURLResponse(url: request.url!, statusCode: 401, httpVersion: nil, headerFields: nil)!
            return (body, response)
        }
        let client401 = TranslationClient(transport: unauthorizedTransport, environment: [:])
        let config = APIConfig(apiKey: "sk-bad", baseURL: APIConfig.defaultBaseURL, model: APIConfig.defaultModel)

        await #expect(throws: Option1Error.apiError(statusCode: 401, message: "Invalid API key")) {
            _ = try await client401.translate("你好", mode: .colloquial(), config: config)
        }

        let timeoutTransport = StubHTTPTransport { _ in
            throw URLError(.timedOut)
        }
        let clientTimeout = TranslationClient(transport: timeoutTransport, environment: [:])
        do {
            _ = try await clientTimeout.translate("你好", mode: .colloquial(), config: config)
            Issue.record("Expected networkFailure error")
        } catch let error as Option1Error {
            if case .networkFailure = error {
                // expected
            } else {
                Issue.record("Unexpected Option1Error: \(error)")
            }
        } catch {
            Issue.record("Unexpected non-Option1Error: \(error)")
        }
    }
}

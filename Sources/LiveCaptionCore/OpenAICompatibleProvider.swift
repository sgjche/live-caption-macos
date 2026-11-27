import Foundation

public final class OpenAICompatibleProvider: TranslationProvider, @unchecked Sendable {
    private let session: URLSession

    public convenience init() {
        self.init(session: Self.makeSession())
    }

    public init(session: URLSession) {
        self.session = session
    }

    public func listModels(
        configuration: ProviderConfiguration
    ) async throws -> [TranslationModel] {
        var request = URLRequest(
            url: configuration.endpoint.modelsURL,
            cachePolicy: .reloadIgnoringLocalAndRemoteCacheData,
            timeoutInterval: 3
        )
        request.httpMethod = "GET"
        applyHeaders(to: &request, configuration: configuration)

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw Self.mapTransportError(error)
        }

        try Self.validateHTTPResponse(response, data: data, invalidModel: false)
        guard let envelope = try? JSONDecoder().decode(ModelListEnvelope.self, from: data) else {
            throw TranslationError.invalidResponse
        }
        let models = envelope.data
            .filter { !$0.id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .sorted { $0.id.localizedStandardCompare($1.id) == .orderedAscending }
        guard !models.isEmpty else { throw TranslationError.noModels }
        return models
    }

    public func translate(
        _ translationRequest: TranslationRequest,
        configuration: ProviderConfiguration
    ) async throws -> TranslationResult {
        guard translationRequest.languageConfiguration.canTranslate else {
            throw TranslationError.invalidLanguagePair
        }
        guard !configuration.modelID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw TranslationError.invalidModel
        }

        var request = URLRequest(
            url: configuration.endpoint.chatCompletionsURL,
            cachePolicy: .reloadIgnoringLocalAndRemoteCacheData,
            timeoutInterval: 12
        )
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        applyHeaders(to: &request, configuration: configuration)
        request.httpBody = try JSONEncoder().encode(
            ChatCompletionRequest(
                model: configuration.modelID,
                messages: [
                    .init(role: "system", content: translationRequest.systemInstruction),
                    .init(role: "user", content: translationRequest.userMessage)
                ],
                temperature: 0.1,
                maxTokens: configuration.preset == .groq ? nil : 128,
                maxCompletionTokens: configuration.preset == .groq ? 128 : nil,
                reasoningEffort: Self.reasoningEffort(for: configuration),
                stream: false
            )
        )

        let startedAt = DispatchTime.now().uptimeNanoseconds
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw Self.mapTransportError(error)
        }

        try Self.validateHTTPResponse(response, data: data, invalidModel: true)
        guard let envelope = try? JSONDecoder().decode(ChatCompletionEnvelope.self, from: data),
              let content = envelope.choices.first?.message.content else {
            throw TranslationError.invalidResponse
        }
        let translatedText = content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !translatedText.isEmpty else { throw TranslationError.emptyTranslation }

        let elapsed = DispatchTime.now().uptimeNanoseconds - startedAt
        return TranslationResult(
            sourceText: translationRequest.sourceText,
            translatedText: translatedText,
            latencyMilliseconds: Double(elapsed) / 1_000_000
        )
    }

    private func applyHeaders(
        to request: inout URLRequest,
        configuration: ProviderConfiguration
    ) {
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let token = configuration.bearerToken?.trimmingCharacters(in: .whitespacesAndNewlines),
           !token.isEmpty {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
    }

    private static func reasoningEffort(
        for configuration: ProviderConfiguration
    ) -> String? {
        if configuration.preset == .ollama {
            return "none"
        }
        if configuration.preset == .groq,
           ["qwen/qwen3.6-27b", "qwen/qwen3.8-27b"].contains(configuration.modelID) {
            return "none"
        }
        return nil
    }

    private static func makeSession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.waitsForConnectivity = false
        return URLSession(configuration: configuration)
    }

    private static func mapTransportError(_ error: Error) -> TranslationError {
        if error is CancellationError { return .cancelled }
        guard let urlError = error as? URLError else { return .connectionUnavailable }
        switch urlError.code {
        case .cancelled:
            return .cancelled
        case .timedOut:
            return .timeout
        case .cannotConnectToHost, .cannotFindHost, .networkConnectionLost,
             .notConnectedToInternet, .dnsLookupFailed:
            return .connectionUnavailable
        default:
            return .connectionUnavailable
        }
    }

    private static func validateHTTPResponse(
        _ response: URLResponse,
        data: Data,
        invalidModel: Bool
    ) throws {
        guard let httpResponse = response as? HTTPURLResponse else {
            throw TranslationError.invalidResponse
        }
        guard (200..<300).contains(httpResponse.statusCode) else {
            if httpResponse.statusCode == 401 || httpResponse.statusCode == 403 {
                throw TranslationError.unauthorized
            }
            let serverError = (try? JSONDecoder().decode(ServerErrorEnvelope.self, from: data))?
                .error
            if invalidModel, isModelSpecific(serverError) {
                throw TranslationError.invalidModel
            }
            throw TranslationError.server(
                statusCode: httpResponse.statusCode,
                message: serverError?.message
            )
        }
    }

    private static func isModelSpecific(_ error: ServerErrorEnvelope.ServerError?) -> Bool {
        guard let error else { return false }
        let details = [error.code, error.type, error.message]
            .compactMap { $0?.lowercased() }
            .joined(separator: " ")
        return details.contains("model_not_found")
            || details.contains("model not found")
            || details.contains("invalid_model")
            || details.contains("invalid model")
            || details.contains("model_not_loaded")
            || details.contains("model not loaded")
            || details.contains("unknown model")
    }
}

private struct ModelListEnvelope: Decodable {
    let data: [TranslationModel]
}

private struct ServerErrorEnvelope: Decodable {
    struct ServerError: Decodable {
        let message: String?
        let type: String?
        let code: String?

        private enum CodingKeys: String, CodingKey {
            case message
            case type
            case code
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            message = try container.decodeIfPresent(String.self, forKey: .message)
            type = try container.decodeIfPresent(String.self, forKey: .type)
            if let stringCode = try? container.decode(String.self, forKey: .code) {
                code = stringCode
            } else if let integerCode = try? container.decode(Int.self, forKey: .code) {
                code = String(integerCode)
            } else {
                code = nil
            }
        }
    }

    let error: ServerError
}

private struct ChatCompletionRequest: Encodable {
    struct Message: Encodable {
        let role: String
        let content: String
    }

    let model: String
    let messages: [Message]
    let temperature: Double
    let maxTokens: Int?
    let maxCompletionTokens: Int?
    let reasoningEffort: String?
    let stream: Bool

    enum CodingKeys: String, CodingKey {
        case model
        case messages
        case temperature
        case maxTokens = "max_tokens"
        case maxCompletionTokens = "max_completion_tokens"
        case reasoningEffort = "reasoning_effort"
        case stream
    }
}

private struct ChatCompletionEnvelope: Decodable {
    struct Choice: Decodable {
        struct Message: Decodable {
            let content: String?
        }

        let message: Message
    }

    let choices: [Choice]
}

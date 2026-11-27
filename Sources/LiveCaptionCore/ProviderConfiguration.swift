import Foundation

public enum ProviderPreset: String, Codable, CaseIterable, Identifiable, Sendable {
    case ollama
    case lmStudio
    case groq
    case custom

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .ollama: "Ollama"
        case .lmStudio: "LM Studio"
        case .groq: "Groq"
        case .custom: "Custom"
        }
    }

    public var defaultBaseURL: URL {
        switch self {
        case .ollama:
            URL(string: "http://127.0.0.1:11434/v1")!
        case .lmStudio:
            URL(string: "http://127.0.0.1:1234/v1")!
        case .groq:
            URL(string: "https://api.groq.com/openai/v1")!
        case .custom:
            URL(string: "http://127.0.0.1:8000/v1")!
        }
    }

    public var requiresBearerToken: Bool {
        self == .groq
    }

    public var isCloudHosted: Bool {
        self == .groq
    }

    public var defaultModelID: String? {
        switch self {
        case .groq:
            "qwen/qwen3.8-27b"
        case .ollama, .lmStudio, .custom:
            nil
        }
    }
}

public struct ProviderEndpoint: Equatable, Sendable {
    public let baseURL: URL

    public init(rawValue: String) throws {
        let trimmed = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard var components = URLComponents(string: trimmed),
              let scheme = components.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = components.host,
              !host.isEmpty,
              components.user == nil,
              components.password == nil,
              components.query == nil,
              components.fragment == nil else {
            throw ProviderConfigurationError.invalidEndpoint
        }

        components.scheme = scheme
        components.host = host.lowercased()
        if (scheme == "http" && components.port == 80)
            || (scheme == "https" && components.port == 443) {
            components.port = nil
        }

        while components.path.count > 1 && components.path.hasSuffix("/") {
            components.path.removeLast()
        }
        if components.path == "/" {
            components.path = ""
        }

        guard let normalizedURL = components.url else {
            throw ProviderConfigurationError.invalidEndpoint
        }
        baseURL = normalizedURL
    }

    public var modelsURL: URL {
        baseURL.appendingPathComponent("models", isDirectory: false)
    }

    public var chatCompletionsURL: URL {
        baseURL
            .appendingPathComponent("chat", isDirectory: true)
            .appendingPathComponent("completions", isDirectory: false)
    }

    public var keychainAccount: String {
        baseURL.absoluteString
    }
}

public enum ProviderConfigurationError: LocalizedError, Equatable {
    case invalidEndpoint

    public var errorDescription: String? {
        switch self {
        case .invalidEndpoint:
            "Enter an absolute HTTP or HTTPS provider base URL, such as http://127.0.0.1:11434/v1."
        }
    }
}

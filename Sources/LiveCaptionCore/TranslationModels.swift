import Foundation

public struct ProviderConfiguration: Equatable, Sendable {
    public let preset: ProviderPreset
    public let endpoint: ProviderEndpoint
    public let modelID: String
    public let bearerToken: String?

    public init(
        preset: ProviderPreset,
        endpoint: ProviderEndpoint,
        modelID: String,
        bearerToken: String? = nil
    ) {
        self.preset = preset
        self.endpoint = endpoint
        self.modelID = modelID
        self.bearerToken = bearerToken
    }
}

public struct TranslationModel: Codable, Equatable, Identifiable, Sendable {
    public let id: String

    public init(id: String) {
        self.id = id
    }
}

public struct TranslationRequest: Equatable, Sendable {
    public let sourceText: String
    public let previousSourceTexts: [String]
    public let languageConfiguration: LanguageConfiguration
    public let sourceLanguageName: String
    public let targetLanguageName: String

    public init(
        sourceText: String,
        previousSourceTexts: [String] = [],
        languageConfiguration: LanguageConfiguration,
        sourceLanguageName: String,
        targetLanguageName: String
    ) {
        self.sourceText = sourceText
        self.previousSourceTexts = Array(
            previousSourceTexts
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
                .suffix(TranslationSourceContextConfiguration.previousCaptionCountRange.upperBound)
        )
        self.languageConfiguration = languageConfiguration
        self.sourceLanguageName = sourceLanguageName
        self.targetLanguageName = targetLanguageName
    }

    public var systemInstruction: String {
        "This is a translation-only task. Translate the current live subtitle from \(sourceLanguageName) (\(languageConfiguration.sourceIdentifier)) to \(targetLanguageName) (\(languageConfiguration.targetIdentifier)). Earlier source subtitles may be provided only to clarify the current subtitle. Translate only the text labeled CURRENT SOURCE SUBTITLE; never translate, repeat, or answer the earlier context. Return only the translated current subtitle. Preserve natural line breaks. Omit isolated OCR fragments or words unrelated to the subtitle. Do not reason, explain, annotate, or quote the source."
    }

    public var userMessage: String {
        let contextSections = previousSourceTexts.enumerated().map { index, text in
            "[EARLIER SOURCE SUBTITLE \(index + 1) — CONTEXT ONLY]\n\(text)"
        }
        return (contextSections + [
            "[CURRENT SOURCE SUBTITLE — TRANSLATE ONLY]\n\(sourceText)"
        ]).joined(separator: "\n\n")
    }
}

public struct TranslationResult: Equatable, Sendable {
    public let sourceText: String
    public let translatedText: String
    public let latencyMilliseconds: Double

    public init(
        sourceText: String,
        translatedText: String,
        latencyMilliseconds: Double
    ) {
        self.sourceText = sourceText
        self.translatedText = translatedText
        self.latencyMilliseconds = latencyMilliseconds
    }
}

public protocol TranslationProvider: Sendable {
    func listModels(
        configuration: ProviderConfiguration
    ) async throws -> [TranslationModel]

    func translate(
        _ request: TranslationRequest,
        configuration: ProviderConfiguration
    ) async throws -> TranslationResult
}

public enum ProviderConnectionState: Equatable, Sendable {
    case notTested
    case testing
    case connected([TranslationModel])
    case failed(String)
}

public enum TranslationError: LocalizedError, Equatable, Sendable {
    case invalidEndpoint
    case connectionUnavailable
    case unauthorized
    case noModels
    case invalidModel
    case invalidLanguagePair
    case timeout
    case invalidResponse
    case emptyTranslation
    case cancelled
    case server(statusCode: Int, message: String?)

    public var errorDescription: String? {
        switch self {
        case .invalidEndpoint:
            "The translation provider endpoint is invalid."
        case .connectionUnavailable:
            "The translation provider is unavailable. Check its connection and try again."
        case .unauthorized:
            "The translation server rejected the API token."
        case .noModels:
            "The translation server returned no models."
        case .invalidModel:
            "The selected model is not available for translation."
        case .invalidLanguagePair:
            "Choose different source and target languages before translating."
        case .timeout:
            "Translation timed out. Try a smaller or already-loaded model."
        case .invalidResponse:
            "The translation server returned an invalid response."
        case .emptyTranslation:
            "The translation model returned no caption text."
        case .cancelled:
            "Translation was cancelled."
        case .server(let statusCode, let message):
            message.map { "Translation server error \(statusCode): \($0)" }
                ?? "Translation server returned HTTP \(statusCode)."
        }
    }
}

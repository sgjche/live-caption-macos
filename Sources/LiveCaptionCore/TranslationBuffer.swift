import Foundation

public struct TranslationBufferConfiguration: Equatable, Sendable {
    public static let capacityRange = 2...5
    public static let defaultCapacity = 3

    public let capacity: Int

    public init(capacity: Int = defaultCapacity) {
        self.capacity = min(
            max(capacity, Self.capacityRange.lowerBound),
            Self.capacityRange.upperBound
        )
    }
}

public enum CaptionTranslationState: Equatable, Sendable {
    case pending
    case translating
    case translated
    case failed(TranslationError)
}

public struct CaptionTranslationItem: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let sessionID: UUID
    public let sequence: UInt64
    public let sourceText: String
    public let translatedText: String?
    public let latencyMilliseconds: Double?
    public let state: CaptionTranslationState

    public init(
        id: UUID = UUID(),
        sessionID: UUID,
        sequence: UInt64,
        sourceText: String,
        translatedText: String? = nil,
        latencyMilliseconds: Double? = nil,
        state: CaptionTranslationState
    ) {
        self.id = id
        self.sessionID = sessionID
        self.sequence = sequence
        self.sourceText = sourceText
        self.translatedText = translatedText
        self.latencyMilliseconds = latencyMilliseconds
        self.state = state
    }
}

public struct TranslationQueueSnapshot: Equatable, Sendable {
    public let sessionID: UUID?
    public let contextGeneration: UInt64
    public let items: [CaptionTranslationItem]
    public let queuedCount: Int
    public let capacity: Int
    public let skippedCount: Int

    public init(
        sessionID: UUID?,
        contextGeneration: UInt64,
        items: [CaptionTranslationItem],
        queuedCount: Int,
        capacity: Int,
        skippedCount: Int
    ) {
        self.sessionID = sessionID
        self.contextGeneration = contextGeneration
        self.items = items
        self.queuedCount = queuedCount
        self.capacity = capacity
        self.skippedCount = skippedCount
    }

    public var isBusy: Bool { queuedCount > 0 }
}

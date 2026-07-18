import Foundation

public struct CaptionHistoryConfiguration: Equatable, Sendable {
    public static let historyLimitRange = 0...20
    public static let defaultHistoryLimit = 3

    public let historyLimit: Int

    public init(historyLimit: Int = defaultHistoryLimit) {
        self.historyLimit = min(
            max(historyLimit, Self.historyLimitRange.lowerBound),
            Self.historyLimitRange.upperBound
        )
    }
}

public struct CaptionHistoryEntry: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let sessionID: UUID
    public let sequence: UInt64
    public let sourceText: String
    public let translatedText: String
    public let latencyMilliseconds: Double?

    public init(
        id: UUID,
        sessionID: UUID,
        sequence: UInt64,
        sourceText: String,
        translatedText: String,
        latencyMilliseconds: Double?
    ) {
        self.id = id
        self.sessionID = sessionID
        self.sequence = sequence
        self.sourceText = sourceText
        self.translatedText = translatedText
        self.latencyMilliseconds = latencyMilliseconds
    }
}

public struct CaptionHistoryStore: Equatable, Sendable {
    public private(set) var current: CaptionHistoryEntry?
    public private(set) var history: [CaptionHistoryEntry] = []

    private var historyLimit: Int
    private var observedSessionID: UUID?
    private var lastObservedSequence: UInt64?

    public init(
        historyLimit: Int = CaptionHistoryConfiguration.defaultHistoryLimit
    ) {
        self.historyLimit = CaptionHistoryConfiguration(
            historyLimit: historyLimit
        ).historyLimit
    }

    public mutating func observe(_ items: [CaptionTranslationItem]) {
        for item in items.sorted(by: { $0.sequence < $1.sequence }) {
            if observedSessionID != item.sessionID {
                current = nil
                history = []
                observedSessionID = item.sessionID
                lastObservedSequence = nil
            }
            guard item.sequence > (lastObservedSequence ?? 0),
                  case .translated = item.state,
                  let translatedText = item.translatedText else {
                continue
            }

            let entry = CaptionHistoryEntry(
                id: item.id,
                sessionID: item.sessionID,
                sequence: item.sequence,
                sourceText: item.sourceText,
                translatedText: translatedText,
                latencyMilliseconds: item.latencyMilliseconds
            )
            lastObservedSequence = item.sequence
            if let current {
                history.append(current)
            }
            current = entry
            trimHistory()
        }
    }

    public mutating func setHistoryLimit(_ value: Int) {
        historyLimit = CaptionHistoryConfiguration(historyLimit: value).historyLimit
        trimHistory()
    }

    public mutating func reset() {
        current = nil
        history = []
        observedSessionID = nil
        lastObservedSequence = nil
    }

    private mutating func trimHistory() {
        history = Array(history.suffix(historyLimit))
    }
}

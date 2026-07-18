import Foundation

public struct TranslationSourceContextConfiguration: Equatable, Sendable {
    public static let previousCaptionCountRange = 0...3
    public static let defaultPreviousCaptionCount = 2
    public static let defaultGapResetIntervalNanoseconds: UInt64 = 8_000_000_000

    public let previousCaptionCount: Int

    public init(
        previousCaptionCount: Int = defaultPreviousCaptionCount
    ) {
        self.previousCaptionCount = min(
            max(previousCaptionCount, Self.previousCaptionCountRange.lowerBound),
            Self.previousCaptionCountRange.upperBound
        )
    }
}

public struct TranslationSourceContextTracker: Equatable, Sendable {
    private let gapResetIntervalNanoseconds: UInt64
    private var recentSourceTexts: [String] = []
    private var stableBlankStartedAtNanoseconds: UInt64?

    public init(
        gapResetIntervalNanoseconds: UInt64 = TranslationSourceContextConfiguration.defaultGapResetIntervalNanoseconds
    ) {
        self.gapResetIntervalNanoseconds = max(1, gapResetIntervalNanoseconds)
    }

    public mutating func observeConfirmedCaption(
        _ sourceText: String,
        at uptimeNanoseconds: UInt64,
        configuration: TranslationSourceContextConfiguration
    ) -> [String] {
        let trimmedSourceText = sourceText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedSourceText.isEmpty else { return [] }

        if let blankStartedAt = stableBlankStartedAtNanoseconds,
           uptimeNanoseconds >= blankStartedAt,
           uptimeNanoseconds - blankStartedAt >= gapResetIntervalNanoseconds {
            recentSourceTexts.removeAll(keepingCapacity: true)
        }
        stableBlankStartedAtNanoseconds = nil

        let context = Array(
            recentSourceTexts.suffix(configuration.previousCaptionCount)
        )
        recentSourceTexts.append(trimmedSourceText)
        if recentSourceTexts.count > TranslationSourceContextConfiguration.previousCaptionCountRange.upperBound {
            recentSourceTexts.removeFirst(
                recentSourceTexts.count
                    - TranslationSourceContextConfiguration.previousCaptionCountRange.upperBound
            )
        }
        return context
    }

    public mutating func markStableBlank(at uptimeNanoseconds: UInt64) {
        if stableBlankStartedAtNanoseconds == nil {
            stableBlankStartedAtNanoseconds = uptimeNanoseconds
        }
    }

    public mutating func seedCurrentCaption(_ sourceText: String) {
        let trimmedSourceText = sourceText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedSourceText.isEmpty else { return }
        recentSourceTexts = [trimmedSourceText]
        stableBlankStartedAtNanoseconds = nil
    }

    public mutating func reset() {
        recentSourceTexts.removeAll(keepingCapacity: true)
        stableBlankStartedAtNanoseconds = nil
    }
}

public struct SubtitleStabilizer {
    private let requiredConsecutiveMatches: Int
    private var candidate: String?
    private var candidateMatchCount = 0
    private var consecutiveBlankCount = 0
    private var lastEmitted: String?

    public init(requiredConsecutiveMatches: Int = 2) {
        self.requiredConsecutiveMatches = max(1, requiredConsecutiveMatches)
    }

    public mutating func observe(_ text: String) -> String? {
        guard !text.isEmpty else {
            candidate = nil
            candidateMatchCount = 0
            consecutiveBlankCount += 1

            guard consecutiveBlankCount == requiredConsecutiveMatches else { return nil }
            lastEmitted = nil
            return ""
        }

        consecutiveBlankCount = 0
        guard text != lastEmitted else { return nil }

        if candidate == text {
            candidateMatchCount += 1
        } else {
            candidate = text
            candidateMatchCount = 1
        }

        guard candidateMatchCount >= requiredConsecutiveMatches else { return nil }

        lastEmitted = text
        candidateMatchCount = 0
        return text
    }
}

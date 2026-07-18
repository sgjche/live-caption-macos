public struct SubtitleCaptureTuning: Equatable, Sendable {
    public static let framesPerSecondRange = 2...8
    public static let confirmationFramesRange = 1...4
    public static let defaultFramesPerSecond = 4
    public static let defaultConfirmationFrames = 2

    public let framesPerSecond: Int
    public let confirmationFrames: Int

    public init(framesPerSecond: Int, confirmationFrames: Int) {
        self.framesPerSecond = Self.framesPerSecondRange.clamp(framesPerSecond)
        self.confirmationFrames = Self.confirmationFramesRange.clamp(confirmationFrames)
    }

    public var estimatedConfirmationDelayMilliseconds: Int {
        guard confirmationFrames > 1 else { return 0 }
        return Int(
            (Double(confirmationFrames - 1) / Double(framesPerSecond) * 1_000)
                .rounded()
        )
    }
}

private extension ClosedRange where Bound == Int {
    func clamp(_ value: Int) -> Int {
        Swift.min(Swift.max(value, lowerBound), upperBound)
    }
}

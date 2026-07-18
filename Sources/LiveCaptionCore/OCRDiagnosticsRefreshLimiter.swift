public struct OCRDiagnosticsRefreshLimiter: Equatable, Sendable {
    public static let defaultMinimumIntervalNanoseconds: UInt64 = 400_000_000

    public let minimumIntervalNanoseconds: UInt64
    private var lastPublicationNanoseconds: UInt64?

    public init(
        minimumIntervalNanoseconds: UInt64 = defaultMinimumIntervalNanoseconds
    ) {
        self.minimumIntervalNanoseconds = max(1, minimumIntervalNanoseconds)
    }

    public func delayBeforeNextPublication(at uptimeNanoseconds: UInt64) -> UInt64 {
        guard let lastPublicationNanoseconds else { return 0 }
        guard uptimeNanoseconds >= lastPublicationNanoseconds else {
            return minimumIntervalNanoseconds
        }
        let elapsed = uptimeNanoseconds - lastPublicationNanoseconds
        return elapsed >= minimumIntervalNanoseconds
            ? 0
            : minimumIntervalNanoseconds - elapsed
    }

    public mutating func recordPublication(at uptimeNanoseconds: UInt64) {
        lastPublicationNanoseconds = uptimeNanoseconds
    }

    public mutating func reset() {
        lastPublicationNanoseconds = nil
    }
}

import Foundation

public struct SoakMetricsSnapshot: Equatable, Sendable {
    public static let csvHeader = [
        "timestamp_utc",
        "elapsed_seconds",
        "cpu_percent",
        "resident_memory_mb",
        "main_actor_delay_ms",
        "is_capturing",
        "ocr_latency_ms",
        "translation_latency_ms",
        "queue_depth",
        "skipped_captions",
    ].joined(separator: ",")

    public let timestamp: Date
    public let elapsedSeconds: Double
    public let cpuPercent: Double?
    public let residentMemoryMegabytes: Double
    public let mainActorDelayMilliseconds: Double
    public let isCapturing: Bool
    public let ocrLatencyMilliseconds: Double?
    public let translationLatencyMilliseconds: Double?
    public let queueDepth: Int
    public let skippedCaptions: Int

    public init(
        timestamp: Date,
        elapsedSeconds: Double,
        cpuPercent: Double?,
        residentMemoryMegabytes: Double,
        mainActorDelayMilliseconds: Double,
        isCapturing: Bool,
        ocrLatencyMilliseconds: Double?,
        translationLatencyMilliseconds: Double?,
        queueDepth: Int,
        skippedCaptions: Int
    ) {
        self.timestamp = timestamp
        self.elapsedSeconds = elapsedSeconds
        self.cpuPercent = cpuPercent
        self.residentMemoryMegabytes = residentMemoryMegabytes
        self.mainActorDelayMilliseconds = mainActorDelayMilliseconds
        self.isCapturing = isCapturing
        self.ocrLatencyMilliseconds = ocrLatencyMilliseconds
        self.translationLatencyMilliseconds = translationLatencyMilliseconds
        self.queueDepth = queueDepth
        self.skippedCaptions = skippedCaptions
    }

    public var csvRow: String {
        let timestampFormatter = ISO8601DateFormatter()
        timestampFormatter.formatOptions = [.withInternetDateTime]
        return [
            timestampFormatter.string(from: timestamp),
            Self.decimal(elapsedSeconds),
            Self.optionalDecimal(cpuPercent),
            Self.decimal(residentMemoryMegabytes),
            Self.decimal(mainActorDelayMilliseconds),
            isCapturing ? "1" : "0",
            Self.optionalDecimal(ocrLatencyMilliseconds),
            Self.optionalDecimal(translationLatencyMilliseconds),
            String(queueDepth),
            String(skippedCaptions),
        ].joined(separator: ",")
    }

    private static func optionalDecimal(_ value: Double?) -> String {
        value.map(decimal) ?? ""
    }

    private static func decimal(_ value: Double) -> String {
        String(
            format: "%.1f",
            locale: Locale(identifier: "en_US_POSIX"),
            value
        )
    }
}

import Darwin
import Foundation
import LiveCaptionCore
import OSLog

struct SoakApplicationMetrics {
    let isCapturing: Bool
    let ocrLatencyMilliseconds: Double?
    let translationLatencyMilliseconds: Double?
    let queueDepth: Int
    let skippedCaptions: Int

    static let unavailable = SoakApplicationMetrics(
        isCapturing: false,
        ocrLatencyMilliseconds: nil,
        translationLatencyMilliseconds: nil,
        queueDepth: 0,
        skippedCaptions: 0
    )
}

@MainActor
final class SoakMetricsRecorder {
    struct Configuration {
        static let outputEnvironmentKey = "LIVE_CAPTION_SOAK_OUTPUT"
        static let intervalEnvironmentKey = "LIVE_CAPTION_SOAK_INTERVAL_SECONDS"
        static let durationEnvironmentKey = "LIVE_CAPTION_SOAK_DURATION_SECONDS"

        let outputURL: URL
        let intervalSeconds: Double
        let durationSeconds: Double

        init?(environment: [String: String]) {
            guard let outputPath = environment[Self.outputEnvironmentKey],
                  outputPath.hasPrefix("/") else {
                return nil
            }

            let requestedInterval = Double(
                environment[Self.intervalEnvironmentKey] ?? ""
            ) ?? 30
            intervalSeconds = min(max(requestedInterval, 1), 3_600)

            let requestedDuration = Double(
                environment[Self.durationEnvironmentKey] ?? ""
            ) ?? 7_200
            durationSeconds = min(max(requestedDuration, intervalSeconds), 86_400)
            outputURL = URL(fileURLWithPath: outputPath).standardizedFileURL
        }
    }

    private static let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "com.jc.LiveCaption",
        category: "SoakTest"
    )

    private let configuration: Configuration
    private let fileHandle: FileHandle
    private var recordingTask: Task<Void, Never>?
    private var previousCPUTimeSeconds: Double?
    private var previousUptimeSeconds: Double?
    private var sampleCount = 0

    private init(configuration: Configuration) throws {
        self.configuration = configuration
        let fileManager = FileManager.default
        try fileManager.createDirectory(
            at: configuration.outputURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let header = SoakMetricsSnapshot.csvHeader + "\n"
        try Data(header.utf8).write(to: configuration.outputURL, options: .atomic)
        fileHandle = try FileHandle(forWritingTo: configuration.outputURL)
        try fileHandle.seekToEnd()
    }

    static func startIfConfigured(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        metricsProvider: @escaping @MainActor () -> SoakApplicationMetrics
    ) -> SoakMetricsRecorder? {
        guard let configuration = Configuration(environment: environment) else {
            return nil
        }

        do {
            let recorder = try SoakMetricsRecorder(configuration: configuration)
            recorder.start(metricsProvider: metricsProvider)
            logger.info("Started opt-in soak metrics recording")
            return recorder
        } catch {
            logger.error(
                "Could not start soak metrics recording: \(error.localizedDescription, privacy: .private(mask: .hash))"
            )
            return nil
        }
    }

    private func start(
        metricsProvider: @escaping @MainActor () -> SoakApplicationMetrics
    ) {
        let maximumSampleIndex = Int(
            floor(configuration.durationSeconds / configuration.intervalSeconds)
        )

        recordingTask = Task { [weak self] in
            guard let self else { return }
            let startUptimeSeconds = ProcessInfo.processInfo.systemUptime
            var expectedWakeUptimeSeconds = startUptimeSeconds

            for sampleIndex in 0...maximumSampleIndex {
                guard !Task.isCancelled else { break }
                if sampleIndex > 0 {
                    expectedWakeUptimeSeconds = ProcessInfo.processInfo.systemUptime
                        + configuration.intervalSeconds
                    let nanoseconds = UInt64(configuration.intervalSeconds * 1_000_000_000)
                    try? await Task.sleep(nanoseconds: nanoseconds)
                    guard !Task.isCancelled else { break }
                }

                let currentUptimeSeconds = ProcessInfo.processInfo.systemUptime
                let schedulingDelayMilliseconds = sampleIndex == 0
                    ? 0
                    : max(
                        0,
                        (currentUptimeSeconds - expectedWakeUptimeSeconds) * 1_000
                    )
                let applicationMetrics = metricsProvider()

                do {
                    try record(
                        timestamp: Date(),
                        elapsedSeconds: currentUptimeSeconds - startUptimeSeconds,
                        mainActorDelayMilliseconds: schedulingDelayMilliseconds,
                        applicationMetrics: applicationMetrics
                    )
                } catch {
                    Self.logger.error(
                        "Soak metrics write failed: \(error.localizedDescription, privacy: .private(mask: .hash))"
                    )
                    break
                }
            }

            finish()
        }
    }

    private func record(
        timestamp: Date,
        elapsedSeconds: Double,
        mainActorDelayMilliseconds: Double,
        applicationMetrics: SoakApplicationMetrics
    ) throws {
        let uptimeSeconds = ProcessInfo.processInfo.systemUptime
        let cpuTimeSeconds = Self.currentCPUTimeSeconds()
        let cpuPercent: Double?
        if let previousCPUTimeSeconds,
           let previousUptimeSeconds,
           let cpuTimeSeconds,
           uptimeSeconds > previousUptimeSeconds {
            cpuPercent = max(
                0,
                ((cpuTimeSeconds - previousCPUTimeSeconds)
                    / (uptimeSeconds - previousUptimeSeconds)) * 100
            )
        } else {
            cpuPercent = nil
        }
        previousCPUTimeSeconds = cpuTimeSeconds
        previousUptimeSeconds = uptimeSeconds

        let snapshot = SoakMetricsSnapshot(
            timestamp: timestamp,
            elapsedSeconds: elapsedSeconds,
            cpuPercent: cpuPercent,
            residentMemoryMegabytes: Self.currentResidentMemoryMegabytes(),
            mainActorDelayMilliseconds: mainActorDelayMilliseconds,
            isCapturing: applicationMetrics.isCapturing,
            ocrLatencyMilliseconds: applicationMetrics.ocrLatencyMilliseconds,
            translationLatencyMilliseconds: applicationMetrics.translationLatencyMilliseconds,
            queueDepth: applicationMetrics.queueDepth,
            skippedCaptions: applicationMetrics.skippedCaptions
        )
        try fileHandle.write(contentsOf: Data((snapshot.csvRow + "\n").utf8))
        fileHandle.synchronizeFile()
        sampleCount += 1
    }

    private func finish() {
        recordingTask = nil
        try? fileHandle.close()
        Self.logger.info(
            "Finished opt-in soak metrics recording with \(self.sampleCount, privacy: .public) samples"
        )
    }

    private static func currentCPUTimeSeconds() -> Double? {
        var usage = rusage()
        guard getrusage(RUSAGE_SELF, &usage) == 0 else { return nil }
        let userSeconds = Double(usage.ru_utime.tv_sec)
            + (Double(usage.ru_utime.tv_usec) / 1_000_000)
        let systemSeconds = Double(usage.ru_stime.tv_sec)
            + (Double(usage.ru_stime.tv_usec) / 1_000_000)
        return userSeconds + systemSeconds
    }

    private static func currentResidentMemoryMegabytes() -> Double {
        var taskInfo = proc_taskinfo()
        let expectedSize = Int32(MemoryLayout<proc_taskinfo>.size)
        let result = withUnsafeMutablePointer(to: &taskInfo) { pointer in
            proc_pidinfo(
                getpid(),
                PROC_PIDTASKINFO,
                0,
                pointer,
                expectedSize
            )
        }
        guard result == expectedSize else { return 0 }
        return Double(taskInfo.pti_resident_size) / 1_048_576
    }
}

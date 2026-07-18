import CoreMedia
import CoreVideo
import Foundation
import LiveCaptionCore
import ScreenCaptureKit

actor ScreenCaptureService {
    typealias FrameHandler = (OCRFrameResult) -> Void
    typealias ErrorHandler = (Error) -> Void

    private var lifecycleGeneration = 0
    private var activeSessionID: UUID?
    private var stream: SCStream?
    private var output: CaptureOutput?

    func start(
        sessionID: UUID,
        region: CaptureRegion,
        languageIdentifier: String,
        recognitionLevel: OCRRecognitionLevel,
        reducesBackgroundText: Bool,
        tuning: SubtitleCaptureTuning,
        onFrame: @escaping FrameHandler,
        onError: @escaping ErrorHandler,
        onStopped: @escaping ErrorHandler
    ) async throws {
        try Task.checkCancellation()
        lifecycleGeneration += 1
        let startGeneration = lifecycleGeneration

        let previousStream = stream
        let previousOutput = output
        activeSessionID = sessionID
        stream = nil
        output = nil
        previousOutput?.invalidate()
        if let previousStream {
            try? await previousStream.stopCapture()
        }
        try Task.checkCancellation()
        try requireCurrentGeneration(startGeneration)

        let content = try await SCShareableContent.excludingDesktopWindows(
            false,
            onScreenWindowsOnly: false
        )
        try Task.checkCancellation()
        try requireCurrentGeneration(startGeneration)

        guard let display = content.displays.first(where: { $0.displayID == region.displayID }) else {
            throw ScreenCaptureServiceError.displayUnavailable
        }
        guard let currentApplication = content.applications.first(where: { $0.processID == getpid() }) else {
            throw ScreenCaptureServiceError.currentApplicationUnavailable
        }

        let filter = SCContentFilter(
            display: display,
            excludingApplications: [currentApplication],
            exceptingWindows: []
        )
        let configuration = Self.configuration(
            for: region,
            display: display,
            framesPerSecond: tuning.framesPerSecond
        )
        let processor = OCRProcessor(
            languageIdentifier: languageIdentifier,
            recognitionLevel: recognitionLevel.visionLevel,
            reducesBackgroundText: reducesBackgroundText,
            confirmationFrames: tuning.confirmationFrames
        )

        let captureOutput = CaptureOutput(
            processor: processor,
            onFrame: onFrame,
            onError: onError,
            onStopped: { [weak self] error in
                if let service = self {
                    Task {
                        await service.handleUnexpectedStop(sessionID: sessionID)
                    }
                }
                onStopped(error)
            }
        )
        let captureStream = SCStream(
            filter: filter,
            configuration: configuration,
            delegate: captureOutput
        )

        do {
            try Task.checkCancellation()
            try captureStream.addStreamOutput(
                captureOutput,
                type: .screen,
                sampleHandlerQueue: captureOutput.sampleHandlerQueue
            )
            try requireCurrentGeneration(startGeneration)

            activeSessionID = sessionID
            stream = captureStream
            output = captureOutput
            try await captureStream.startCapture()
            try Task.checkCancellation()

            guard lifecycleGeneration == startGeneration,
                  activeSessionID == sessionID,
                  stream === captureStream else {
                captureOutput.invalidate()
                try? await captureStream.stopCapture()
                throw CancellationError()
            }
        } catch {
            captureOutput.invalidate()
            if activeSessionID == sessionID {
                activeSessionID = nil
                stream = nil
                output = nil
            }
            throw error
        }
    }

    func stop(sessionID: UUID?) async {
        if let sessionID,
           let activeSessionID,
           activeSessionID != sessionID {
            return
        }

        lifecycleGeneration += 1
        let activeStream = stream
        let activeOutput = output
        activeSessionID = nil
        stream = nil
        output = nil
        activeOutput?.invalidate()
        if let activeStream {
            try? await activeStream.stopCapture()
        }
    }

    private func handleUnexpectedStop(sessionID: UUID) {
        guard activeSessionID == sessionID else { return }
        lifecycleGeneration += 1
        activeSessionID = nil
        output?.invalidate()
        output = nil
        stream = nil
    }

    private func requireCurrentGeneration(_ expected: Int) throws {
        guard lifecycleGeneration == expected else { throw CancellationError() }
    }

    private static func configuration(
        for region: CaptureRegion,
        display: SCDisplay,
        framesPerSecond: Int
    ) -> SCStreamConfiguration {
        let sourceRect = region.sourceRect
        let pointPixelScale = CGFloat(display.width) / max(display.frame.width, 1)
        let configuration = SCStreamConfiguration()
        configuration.sourceRect = sourceRect
        configuration.width = max(1, Int((sourceRect.width * pointPixelScale).rounded()))
        configuration.height = max(1, Int((sourceRect.height * pointPixelScale).rounded()))
        configuration.minimumFrameInterval = CMTime(
            value: 1,
            timescale: CMTimeScale(max(1, framesPerSecond))
        )
        configuration.queueDepth = 2
        configuration.showsCursor = false
        configuration.capturesAudio = false
        configuration.pixelFormat = kCVPixelFormatType_32BGRA
        return configuration
    }
}

private final class CaptureOutput: NSObject, SCStreamOutput, SCStreamDelegate {
    let sampleHandlerQueue = DispatchQueue(
        label: "com.jc.livecaption.capture-output",
        qos: .userInitiated
    )

    private let ocrQueue = DispatchQueue(
        label: "com.jc.livecaption.ocr",
        qos: .userInitiated
    )
    private let stateLock = NSLock()
    private let processor: OCRProcessor
    private let onFrame: ScreenCaptureService.FrameHandler
    private let onError: ScreenCaptureService.ErrorHandler
    private let onStopped: ScreenCaptureService.ErrorHandler

    private var isActive = true
    private var workerIsRunning = false
    private var pendingFrame: PendingFrame?

    init(
        processor: OCRProcessor,
        onFrame: @escaping ScreenCaptureService.FrameHandler,
        onError: @escaping ScreenCaptureService.ErrorHandler,
        onStopped: @escaping ScreenCaptureService.ErrorHandler
    ) {
        self.processor = processor
        self.onFrame = onFrame
        self.onError = onError
        self.onStopped = onStopped
    }

    func invalidate() {
        stateLock.lock()
        isActive = false
        pendingFrame = nil
        stateLock.unlock()
    }

    func stream(
        _ stream: SCStream,
        didOutputSampleBuffer sampleBuffer: CMSampleBuffer,
        of outputType: SCStreamOutputType
    ) {
        guard outputType == .screen else { return }
        guard sampleBuffer.isValid else { return }
        guard let pixelBuffer = sampleBuffer.imageBuffer else { return }
        submit(pixelBuffer)
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        guard deactivateForUnexpectedStop() else { return }
        DispatchQueue.main.async { [onStopped] in
            onStopped(error)
        }
    }

    private func submit(_ pixelBuffer: CVPixelBuffer) {
        stateLock.lock()
        guard isActive else {
            stateLock.unlock()
            return
        }

        pendingFrame = PendingFrame(
            pixelBuffer: pixelBuffer,
            capturedAtUptimeNanoseconds: DispatchTime.now().uptimeNanoseconds
        )
        let shouldStartWorker = !workerIsRunning
        if shouldStartWorker {
            workerIsRunning = true
        }
        stateLock.unlock()

        if shouldStartWorker {
            ocrQueue.async { [weak self] in
                self?.drainLatestFrames()
            }
        }
    }

    private func drainLatestFrames() {
        while let frame = takeLatestFrame() {
            do {
                let result = try processor.recognize(
                    pixelBuffer: frame.pixelBuffer,
                    capturedAtUptimeNanoseconds: frame.capturedAtUptimeNanoseconds
                )
                deliverIfActive {
                    self.onFrame(result)
                }
            } catch {
                deliverIfActive {
                    self.onError(error)
                }
            }
        }
    }

    private func takeLatestFrame() -> PendingFrame? {
        stateLock.lock()
        defer { stateLock.unlock() }

        guard isActive, let frame = pendingFrame else {
            workerIsRunning = false
            return nil
        }
        pendingFrame = nil
        return frame
    }

    private func deliverIfActive(_ delivery: @escaping () -> Void) {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.activeState else { return }
            delivery()
        }
    }

    private var activeState: Bool {
        stateLock.lock()
        defer { stateLock.unlock() }
        return isActive
    }

    private func deactivateForUnexpectedStop() -> Bool {
        stateLock.lock()
        defer { stateLock.unlock() }

        guard isActive else { return false }
        isActive = false
        pendingFrame = nil
        return true
    }
}

private struct PendingFrame {
    let pixelBuffer: CVPixelBuffer
    let capturedAtUptimeNanoseconds: UInt64
}

private enum ScreenCaptureServiceError: LocalizedError {
    case currentApplicationUnavailable
    case displayUnavailable

    var errorDescription: String? {
        switch self {
        case .currentApplicationUnavailable:
            "Live Caption could not exclude its own windows from capture. Try reopening the app."
        case .displayUnavailable:
            "The selected display is no longer available. Select the subtitle area again."
        }
    }
}

import Combine
import Foundation
import LiveCaptionCore

struct OCRDiagnosticsSnapshot: Equatable {
    let rawText: String
    let latencyMilliseconds: Double?
    let recognizedLineCount: Int
    let averageConfidence: Float?

    static let empty = OCRDiagnosticsSnapshot(
        rawText: "",
        latencyMilliseconds: nil,
        recognizedLineCount: 0,
        averageConfidence: nil
    )
}

@MainActor
final class OCRDiagnosticsModel: ObservableObject {
    @Published private(set) var snapshot = OCRDiagnosticsSnapshot.empty

    private var pendingSnapshot: OCRDiagnosticsSnapshot?
    private var publicationTask: Task<Void, Never>?
    private var refreshLimiter = OCRDiagnosticsRefreshLimiter()

    func submit(_ result: OCRFrameResult) {
        pendingSnapshot = OCRDiagnosticsSnapshot(
            rawText: result.rawText,
            latencyMilliseconds: result.latencyMilliseconds,
            recognizedLineCount: result.recognizedLineCount,
            averageConfidence: result.averageConfidence
        )

        guard publicationTask == nil else { return }
        let now = DispatchTime.now().uptimeNanoseconds
        let delay = refreshLimiter.delayBeforeNextPublication(at: now)
        guard delay > 0 else {
            publishPendingSnapshot(at: now)
            return
        }

        publicationTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: delay)
            guard !Task.isCancelled else { return }
            self?.publishPendingSnapshot(
                at: DispatchTime.now().uptimeNanoseconds
            )
        }
    }

    func reset() {
        publicationTask?.cancel()
        publicationTask = nil
        pendingSnapshot = nil
        refreshLimiter.reset()
        snapshot = .empty
    }

    private func publishPendingSnapshot(at uptimeNanoseconds: UInt64) {
        publicationTask = nil
        guard let pendingSnapshot else { return }
        self.pendingSnapshot = nil
        snapshot = pendingSnapshot
        refreshLimiter.recordPublication(at: uptimeNanoseconds)
    }
}

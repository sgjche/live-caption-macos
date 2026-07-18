import CoreVideo
import Foundation
import LiveCaptionCore
import Vision

final class OCRProcessor {
    private let request: VNRecognizeTextRequest
    private let isRightToLeft: Bool
    private let reducesBackgroundText: Bool
    private var stabilizer: SubtitleStabilizer

    init(
        languageIdentifier: String,
        recognitionLevel: VNRequestTextRecognitionLevel,
        reducesBackgroundText: Bool,
        confirmationFrames: Int
    ) {
        request = VNRecognizeTextRequest()
        request.revision = VNRecognizeTextRequestRevision3
        request.recognitionLevel = recognitionLevel
        request.recognitionLanguages = [languageIdentifier]
        request.usesLanguageCorrection = true

        isRightToLeft = Locale.Language(identifier: languageIdentifier).characterDirection == .rightToLeft
        self.reducesBackgroundText = reducesBackgroundText
        stabilizer = SubtitleStabilizer(
            requiredConsecutiveMatches: confirmationFrames
        )
    }

    func recognize(
        pixelBuffer: CVPixelBuffer,
        capturedAtUptimeNanoseconds: UInt64
    ) throws -> OCRFrameResult {
        let handler = VNImageRequestHandler(
            cvPixelBuffer: pixelBuffer,
            orientation: .up,
            options: [:]
        )
        try handler.perform([request])

        let candidates = (request.results ?? [])
            .compactMap { observation -> SubtitleLineCandidate? in
                guard let candidate = observation.topCandidates(1).first else { return nil }
                guard candidate.confidence >= 0.2 else { return nil }
                return SubtitleLineCandidate(
                    text: candidate.string,
                    confidence: candidate.confidence,
                    boundingBox: observation.boundingBox
                )
            }
        let lines = SubtitleLineFilter.selectSubtitleLines(
            from: candidates,
            isEnabled: reducesBackgroundText
        )
            .sorted { lhs, rhs in
                Self.readingOrder(lhs, rhs, rightToLeft: isRightToLeft)
            }

        let rawText = SubtitleTextNormalizer.normalize(lines: lines.map(\.text))
        let stableText = stabilizer.observe(rawText)
        let elapsed = DispatchTime.now().uptimeNanoseconds - capturedAtUptimeNanoseconds
        let confidence = lines.isEmpty
            ? 0
            : lines.reduce(0) { $0 + $1.confidence } / Float(lines.count)

        return OCRFrameResult(
            rawText: rawText,
            stableText: stableText,
            latencyMilliseconds: Double(elapsed) / 1_000_000,
            recognizedLineCount: lines.count,
            averageConfidence: confidence
        )
    }

    private static func readingOrder(
        _ lhs: SubtitleLineCandidate,
        _ rhs: SubtitleLineCandidate,
        rightToLeft: Bool
    ) -> Bool {
        if abs(lhs.boundingBox.midY - rhs.boundingBox.midY) > 0.05 {
            return lhs.boundingBox.midY > rhs.boundingBox.midY
        }
        return rightToLeft
            ? lhs.boundingBox.maxX > rhs.boundingBox.maxX
            : lhs.boundingBox.minX < rhs.boundingBox.minX
    }
}

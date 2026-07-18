import LiveCaptionCore
import SwiftUI

struct CaptionOutputView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var diagnostics: OCRDiagnosticsModel

    var body: some View {
        GroupBox("Live Captions") {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 14) {
                    Text("Translation timeline")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Label(
                        "Queue: \(model.translationQueueCount)/\(model.translationBufferCapacity)",
                        systemImage: "text.line.first.and.arrowtriangle.forward"
                    )
                    Label(
                        "Skipped: \(model.translationSkippedCount)",
                        systemImage: "forward.end"
                    )
                    .foregroundStyle(model.translationSkippedCount > 0 ? .orange : .secondary)
                }
                .font(.caption)

                if model.translationItems.isEmpty {
                    Text(translationPlaceholder)
                        .font(.system(size: 17, design: .rounded))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 48, alignment: .topLeading)
                } else {
                    VStack(spacing: 8) {
                        ForEach(model.translationItems) { item in
                            captionRow(item)
                        }
                    }
                }

                if let error = model.translationError,
                   !model.translationItems.contains(where: { item in
                       if case .failed = item.state { return true }
                       return false
                   }) {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(.orange)
                        .textSelection(.enabled)
                }

                Divider()

                outputBlock(
                    title: confirmedSubtitleTitle,
                    text: model.stableText,
                    placeholder: "Waiting for a confirmed subtitle…",
                    height: 58
                )

                outputBlock(
                    title: "Current OCR frame (diagnostic; may contain brief background text)",
                    text: diagnostics.snapshot.rawText,
                    placeholder: "Waiting for recognized text…",
                    height: 58
                )

                HStack(spacing: 18) {
                    metric(
                        "OCR latency",
                        diagnostics.snapshot.latencyMilliseconds.map { String(format: "%.0f ms", $0) } ?? "—"
                    )
                    metric(
                        "Last translation",
                        model.translationLatencyMilliseconds.map { String(format: "%.0f ms", $0) } ?? "—"
                    )
                    metric("Lines", "\(diagnostics.snapshot.recognizedLineCount)")
                    metric(
                        "Confidence",
                        diagnostics.snapshot.averageConfidence.map { String(format: "%.0f%%", $0 * 100) } ?? "—"
                    )
                }

                if let error = model.lastError {
                    Label(error, systemImage: "exclamationmark.octagon.fill")
                        .foregroundStyle(.red)
                        .textSelection(.enabled)
                }
            }
            .padding(.vertical, 4)
        }
    }

    private func captionRow(_ item: CaptionTranslationItem) -> some View {
        HStack(alignment: .top, spacing: 10) {
            stateIndicator(item.state)
                .frame(width: 18, height: 22)

            VStack(alignment: .leading, spacing: 4) {
                Text(item.translatedText ?? item.sourceText)
                    .font(.system(size: 17, design: .rounded))
                    .lineLimit(4)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)

                switch item.state {
                case .pending:
                    Text("Waiting to translate · source caption")
                        .foregroundStyle(.secondary)
                case .translating:
                    Text("Translating · source caption")
                        .foregroundStyle(.secondary)
                case .translated:
                    if let latency = item.latencyMilliseconds {
                        Text(String(format: "Translated in %.0f ms", latency))
                            .foregroundStyle(.secondary)
                    }
                case .failed(let error):
                    Text(error.localizedDescription)
                        .foregroundStyle(.orange)
                        .textSelection(.enabled)
                }
            }
            .font(.caption)
        }
        .padding(10)
        .background(.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
    }

    @ViewBuilder
    private func stateIndicator(_ state: CaptionTranslationState) -> some View {
        switch state {
        case .pending:
            Image(systemName: "clock")
                .foregroundStyle(.secondary)
        case .translating:
            ProgressView()
                .controlSize(.small)
        case .translated:
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(.green)
        case .failed:
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
        }
    }

    private var translationPlaceholder: String {
        if model.translationIsReady { return "Waiting for confirmed source text…" }
        return "Translation inactive; OCR capture remains available."
    }

    private var confirmedSubtitleTitle: String {
        if model.confirmationFrames == 1 {
            return "Confirmed source subtitle (immediate)"
        }
        return "Confirmed source subtitle (\(model.confirmationFrames) matching frames)"
    }

    private func outputBlock(
        title: String,
        text: String,
        placeholder: String,
        height: CGFloat
    ) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            Text(text.isEmpty ? placeholder : text)
                .font(.system(size: 17, design: .rounded))
                .foregroundStyle(text.isEmpty ? .secondary : .primary)
                .textSelection(.enabled)
                .lineLimit(3)
                .frame(maxWidth: .infinity, minHeight: height, maxHeight: height, alignment: .topLeading)
                .clipped()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func metric(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.system(.body, design: .monospaced).weight(.medium))
        }
    }
}

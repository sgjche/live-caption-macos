import LiveCaptionCore
import SwiftUI

struct OCRSettingsView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        GroupBox("3. OCR") {
            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 12) {
                GridRow {
                    Text("Source language")
                    Picker("Source language", selection: $model.selectedLanguage) {
                        ForEach(model.supportedLanguages) { language in
                            Text("\(language.displayName) — \(language.identifier)")
                                .tag(language.identifier)
                        }
                    }
                    .labelsHidden()
                    .disabled(model.isCapturing)
                }

                GridRow {
                    Text("Recognition")
                    Picker("Recognition level", selection: $model.recognitionLevel) {
                        ForEach(OCRRecognitionLevel.allCases) { level in
                            Text(level.title).tag(level)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .disabled(model.isCapturing)
                }

                GridRow {
                    Text("Noise reduction")
                    VStack(alignment: .leading, spacing: 3) {
                        Toggle("Reduce background text", isOn: $model.reducesBackgroundText)
                            .toggleStyle(.switch)
                            .disabled(model.isCapturing)
                        Text("Favors a centered, coherent subtitle block. Turn it off if real subtitles are omitted.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                GridRow {
                    Text("Sampling rate")
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 10) {
                            Slider(
                                value: samplingRateBinding,
                                in: Double(SubtitleCaptureTuning.framesPerSecondRange.lowerBound)...Double(SubtitleCaptureTuning.framesPerSecondRange.upperBound),
                                step: 1
                            )
                            .accessibilityLabel("Sampling rate")
                            .accessibilityValue("\(model.captureFramesPerSecond) frames per second")
                            Text("\(model.captureFramesPerSecond) FPS")
                                .monospacedDigit()
                                .frame(width: 52, alignment: .trailing)
                        }
                        Text("Higher rates catch shorter subtitles but use more processing.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text("Screen capture and Vision OCR always run on this Mac, even with a cloud translation provider.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .disabled(model.isCapturing)
                }

                GridRow {
                    Text("Confirmation")
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 10) {
                            Slider(
                                value: confirmationFramesBinding,
                                in: Double(SubtitleCaptureTuning.confirmationFramesRange.lowerBound)...Double(SubtitleCaptureTuning.confirmationFramesRange.upperBound),
                                step: 1
                            )
                            .accessibilityLabel("Confirmation frames")
                            .accessibilityValue("\(model.confirmationFrames) matching frames")
                            Text("\(model.confirmationFrames)×")
                                .monospacedDigit()
                                .frame(width: 52, alignment: .trailing)
                        }
                        Text("\(model.confirmationDelayDescription). More matches reduce noise but can miss brief subtitles.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .disabled(model.isCapturing)
                }
            }
            .padding(.vertical, 4)
        }
    }

    private var samplingRateBinding: Binding<Double> {
        Binding(
            get: { Double(model.captureFramesPerSecond) },
            set: { model.captureFramesPerSecond = Int($0.rounded()) }
        )
    }

    private var confirmationFramesBinding: Binding<Double> {
        Binding(
            get: { Double(model.confirmationFrames) },
            set: { model.confirmationFrames = Int($0.rounded()) }
        )
    }
}

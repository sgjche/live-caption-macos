import LiveCaptionCore
import SwiftUI

struct SessionControlsView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                if model.isCapturing {
                    Button(model.isStopping ? "Stopping…" : "Stop Capture") {
                        model.stopCapture()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.red)
                    .disabled(model.isStopping)
                } else {
                    Button("Start Captions") {
                        model.startCapture()
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(!model.canStart)
                }

                ProgressView()
                    .controlSize(.small)
                    .opacity(model.isCapturing ? 1 : 0)

                Text(model.statusMessage)
                    .foregroundStyle(.secondary)

                Spacer()
            }

            HStack(spacing: 10) {
                Button(model.isCaptionPanelVisible ? "Hide Caption Panel" : "Show Caption Panel") {
                    if model.isCaptionPanelVisible {
                        model.hideCaptionPanel()
                    } else {
                        model.showCaptionPanel()
                    }
                }

                if model.captionPanelMode == .placement {
                    Button("Use Watching Mode") {
                        model.watchCaptionPanel()
                    }
                    .buttonStyle(.borderedProminent)
                    .help("Make the caption panel borderless and click-through")
                } else {
                    Button("Place Caption Panel") {
                        model.placeCaptionPanel()
                    }
                    .help("Show a subtle border so the panel can be dragged and resized")
                }

                Label(
                    panelStatus,
                    systemImage: model.captionPanelMode == .watching
                        ? "cursorarrow.slash"
                        : "arrow.up.left.and.arrow.down.right"
                )
                .font(.caption)
                .foregroundStyle(.secondary)

                Spacer()
            }

            HStack(spacing: 10) {
                Label("Caption font", systemImage: "textformat.size")
                    .foregroundStyle(.secondary)

                Slider(
                    value: fontSizeBinding,
                    in: CaptionAppearanceConfiguration.fontSizeRange,
                    step: 1
                )
                .frame(maxWidth: 260)
                .accessibilityLabel("Floating caption font size")

                Text("\(Int(model.captionFontSize.rounded())) pt")
                    .font(.system(.body, design: .monospaced))
                    .frame(width: 52, alignment: .trailing)

                Spacer()
            }
        }
    }

    private var panelStatus: String {
        guard model.isCaptionPanelVisible else { return "Panel hidden" }
        return model.captionPanelMode == .watching
            ? "Watching · click-through"
            : "Placement · drag or resize"
    }

    private var fontSizeBinding: Binding<Double> {
        Binding(
            get: { model.captionFontSize },
            set: model.updateCaptionFontSize
        )
    }
}

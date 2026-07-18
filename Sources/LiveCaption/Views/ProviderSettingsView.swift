import LiveCaptionCore
import SwiftUI

struct ProviderSettingsView: View {
    @ObservedObject var model: AppModel
    @State private var token = ""

    var body: some View {
        Form {
            Section("Provider API Token") {
                LabeledContent("Provider", value: model.providerPreset.title)
                LabeledContent("Endpoint", value: model.providerEndpoint)

                SecureField(
                    model.providerPreset.requiresBearerToken
                        ? "Required Groq API token"
                        : "Optional bearer token",
                    text: $token
                )
                    .textContentType(.password)

                HStack {
                    Button("Save Token") {
                        model.saveProviderToken(token)
                        token = ""
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                    Button("Clear Token") {
                        model.clearProviderToken()
                        token = ""
                    }
                    .disabled(!model.hasStoredProviderToken)
                }

                Label(
                    model.tokenStatusMessage,
                    systemImage: model.hasStoredProviderToken ? "checkmark.circle.fill" : "info.circle"
                )
                .foregroundStyle(model.hasStoredProviderToken ? .green : .secondary)
            }

            Section("Floating Captions") {
                LabeledContent("Temporary history") {
                    HStack(spacing: 12) {
                        Slider(
                            value: historyLimitBinding,
                            in: Double(CaptionHistoryConfiguration.historyLimitRange.lowerBound)...Double(CaptionHistoryConfiguration.historyLimitRange.upperBound),
                            step: 1
                        )
                        .frame(width: 220)
                        .accessibilityLabel("Temporary caption history length")
                        Text(historyLimitLabel)
                            .font(.system(.body, design: .monospaced))
                            .frame(width: 72, alignment: .trailing)
                    }
                }

                Text("Completed captions are kept only in memory and disappear when the app quits. Zero keeps only the current caption.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                LabeledContent("Text size") {
                    HStack(spacing: 12) {
                        Slider(
                            value: fontSizeBinding,
                            in: CaptionAppearanceConfiguration.fontSizeRange
                        )
                        .frame(width: 220)
                        Text("\(Int(model.captionFontSize.rounded())) pt")
                            .font(.system(.body, design: .monospaced))
                            .frame(width: 72, alignment: .trailing)
                    }
                }

                LabeledContent("Background") {
                    HStack(spacing: 12) {
                        Slider(
                            value: backgroundOpacityBinding,
                            in: CaptionAppearanceConfiguration.backgroundOpacityRange
                        )
                        .frame(width: 220)
                        Text("\(Int((model.captionBackgroundOpacity * 100).rounded()))%")
                            .font(.system(.body, design: .monospaced))
                            .frame(width: 72, alignment: .trailing)
                    }
                }

                LabeledContent("Padding") {
                    HStack(spacing: 12) {
                        Slider(
                            value: paddingBinding,
                            in: CaptionAppearanceConfiguration.paddingRange
                        )
                        .frame(width: 220)
                        Text("\(Int(model.captionPadding.rounded())) pt")
                            .font(.system(.body, design: .monospaced))
                            .frame(width: 72, alignment: .trailing)
                    }
                }

                HStack {
                    Button("Place Caption Panel") {
                        model.placeCaptionPanel()
                    }
                    .buttonStyle(.borderedProminent)

                    Button("Watching Mode") {
                        model.watchCaptionPanel()
                    }

                    Button("Hide") {
                        model.hideCaptionPanel()
                    }
                    .disabled(!model.isCaptionPanelVisible)

                    Spacer()

                    Text(model.captionPanelMode.title)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 560, height: 590)
        .onAppear {
            model.refreshTokenStatus()
        }
    }

    private var historyLimitBinding: Binding<Double> {
        Binding(
            get: { Double(model.captionHistoryLimit) },
            set: { model.updateCaptionHistoryLimit(Int($0.rounded())) }
        )
    }

    private var fontSizeBinding: Binding<Double> {
        Binding(
            get: { model.captionFontSize },
            set: model.updateCaptionFontSize
        )
    }

    private var backgroundOpacityBinding: Binding<Double> {
        Binding(
            get: { model.captionBackgroundOpacity },
            set: model.updateCaptionBackgroundOpacity
        )
    }

    private var paddingBinding: Binding<Double> {
        Binding(
            get: { model.captionPadding },
            set: model.updateCaptionPadding
        )
    }

    private var historyLimitLabel: String {
        model.captionHistoryLimit == 0
            ? "Off"
            : "\(model.captionHistoryLimit)"
    }
}

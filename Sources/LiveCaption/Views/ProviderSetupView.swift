import LiveCaptionCore
import SwiftUI

struct ProviderSetupView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        GroupBox("4. Translation") {
            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 12) {
                GridRow {
                    Text("Target language")
                    Picker("Target language", selection: targetLanguageBinding) {
                        ForEach(model.targetLanguages) { language in
                            Text("\(language.displayName) — \(language.identifier)")
                                .tag(language.identifier)
                        }
                    }
                    .labelsHidden()
                }

                GridRow {
                    Text("Provider")
                    Picker("Provider", selection: providerBinding) {
                        ForEach(ProviderPreset.allCases) { preset in
                            Text(preset.title).tag(preset)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                }

                GridRow {
                    Text("Base URL")
                    TextField(
                        model.providerPreset.defaultBaseURL.absoluteString,
                        text: endpointBinding
                    )
                        .textFieldStyle(.roundedBorder)
                        .accessibilityLabel("Translation provider base URL")
                }

                GridRow {
                    Text("Connection")
                    HStack(spacing: 10) {
                        Button("Test Connection") {
                            model.testProviderConnection()
                        }
                        .disabled(
                            isTesting
                                || model.providerEndpoint.isEmpty
                                || (model.providerPreset.requiresBearerToken
                                    && !model.hasStoredProviderToken)
                        )

                        if isTesting {
                            ProgressView()
                                .controlSize(.small)
                        }

                        Label(model.providerStatusDescription, systemImage: statusSymbol)
                            .foregroundStyle(statusColor)

                        Spacer()

                        SettingsLink {
                            Label("API Token…", systemImage: "key")
                        }
                    }
                }

                GridRow {
                    Text("Model")
                    Picker("Model", selection: modelBinding) {
                        Text("Select a model").tag("")
                        if !model.selectedModelID.isEmpty,
                           !model.availableModels.contains(where: { $0.id == model.selectedModelID }) {
                            Text("\(model.selectedModelID) — not verified")
                                .tag(model.selectedModelID)
                        }
                        ForEach(model.availableModels) { translationModel in
                            Text(translationModel.id).tag(translationModel.id)
                        }
                    }
                    .labelsHidden()
                    .disabled(model.availableModels.isEmpty)
                }

                GridRow {
                    Text("Translation buffer")
                    HStack(spacing: 12) {
                        Slider(
                            value: bufferCapacityBinding,
                            in: Double(TranslationBufferConfiguration.capacityRange.lowerBound)...Double(TranslationBufferConfiguration.capacityRange.upperBound),
                            step: 1
                        )
                        .accessibilityLabel("Translation buffer capacity")
                        Text("\(model.translationBufferCapacity) captions")
                            .font(.system(.body, design: .monospaced))
                            .frame(width: 88, alignment: .trailing)
                    }
                    .disabled(model.isCapturing)
                }

                GridRow {
                    Text("")
                    Text("Keeps a short, serial translation backlog. When full, the oldest waiting caption is skipped.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                GridRow {
                    Text("Source context")
                    Picker("Previous source captions", selection: sourceContextCountBinding) {
                        Text("Off").tag(0)
                        Text("1 previous").tag(1)
                        Text("2 previous").tag(2)
                        Text("3 previous").tag(3)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .disabled(model.isCapturing)
                }

                GridRow {
                    Text("")
                    Text("Sends prior confirmed source text only as context and translates only the clearly labeled current subtitle. Context clears after an 8-second subtitle gap or a session, language, provider, or model change.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                GridRow {
                    Text("")
                    VStack(alignment: .leading, spacing: 3) {
                        if let disclosure = model.providerDataDisclosure {
                            Label(disclosure, systemImage: "cloud.fill")
                                .foregroundStyle(.tint)
                        }
                        Label(
                            model.translationAvailabilityDescription,
                            systemImage: model.translationIsReady
                                ? "checkmark.circle.fill"
                                : "info.circle"
                        )
                        .foregroundStyle(model.translationIsReady ? .green : .secondary)
                        Text("The model list may include non-chat models; choose one that supports chat/instruct text generation.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .padding(.vertical, 4)
        }
    }

    private var providerBinding: Binding<ProviderPreset> {
        Binding(
            get: { model.providerPreset },
            set: model.selectProvider
        )
    }

    private var endpointBinding: Binding<String> {
        Binding(
            get: { model.providerEndpoint },
            set: model.updateProviderEndpoint
        )
    }

    private var modelBinding: Binding<String> {
        Binding(
            get: { model.selectedModelID },
            set: model.selectModel
        )
    }

    private var targetLanguageBinding: Binding<String> {
        Binding(
            get: { model.selectedTargetLanguage },
            set: model.selectTargetLanguage
        )
    }

    private var bufferCapacityBinding: Binding<Double> {
        Binding(
            get: { Double(model.translationBufferCapacity) },
            set: { model.updateTranslationBufferCapacity(Int($0.rounded())) }
        )
    }

    private var sourceContextCountBinding: Binding<Int> {
        Binding(
            get: { model.translationSourceContextCount },
            set: model.updateTranslationSourceContextCount
        )
    }

    private var isTesting: Bool {
        if case .testing = model.providerConnectionState { return true }
        return false
    }

    private var statusSymbol: String {
        switch model.providerConnectionState {
        case .notTested: "circle.dotted"
        case .testing: "arrow.triangle.2.circlepath"
        case .connected: "checkmark.circle.fill"
        case .failed: "exclamationmark.triangle.fill"
        }
    }

    private var statusColor: Color {
        switch model.providerConnectionState {
        case .connected: .green
        case .failed: .orange
        case .notTested, .testing: .secondary
        }
    }
}

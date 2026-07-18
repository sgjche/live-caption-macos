import AppKit
import SwiftUI

struct MainControlView: View {
    let model: AppModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header
                CaptureSetupView(model: model)
                OCRSettingsView(model: model)
                ProviderSetupView(model: model)
                SessionControlsView(model: model)
                CaptionOutputView(
                    model: model,
                    diagnostics: model.ocrDiagnostics
                )
            }
            .padding(24)
        }
        .tint(LiveCaptionBrand.accent)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            model.refreshPermissionStatus()
            model.refreshTokenStatus()
        }
    }

    private var header: some View {
        HStack(spacing: 16) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .interpolation(.high)
                .frame(width: 62, height: 62)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 5) {
                Text("Live Caption")
                    .font(.largeTitle.bold())
                Text("Screen subtitles, translated while you watch.")
                    .font(.headline)
                    .foregroundStyle(.secondary)
                Text("OCR stays on your Mac. Translation uses only the provider you select.")
                    .font(.subheadline)
                    .foregroundStyle(.tertiary)
            }

            Spacer(minLength: 12)

            Text("Technical preview")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.tint)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(
                    .tint.opacity(0.10),
                    in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                )
        }
        .padding(16)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(.tint.opacity(0.16), lineWidth: 1)
        }
    }
}

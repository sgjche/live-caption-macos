import SwiftUI

struct CaptureSetupView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            GroupBox("1. Screen Recording") {
                HStack(spacing: 12) {
                    Label(
                        model.permissionGranted ? "Permission granted" : "Permission required",
                        systemImage: model.permissionGranted
                            ? "checkmark.circle.fill"
                            : "exclamationmark.triangle.fill"
                    )
                    .foregroundStyle(model.permissionGranted ? .green : .orange)

                    Spacer()

                    if !model.permissionGranted {
                        Button("Request Permission") {
                            model.requestPermission()
                        }
                        .buttonStyle(.borderedProminent)
                    }

                    Button("Refresh") {
                        model.refreshPermissionStatus()
                    }
                }
                .padding(.vertical, 4)
            }

            GroupBox("2. Subtitle Area") {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(model.captureRegionDescription)
                        Text("The rectangle stays fixed on the selected display.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Button(model.captureRegion == nil ? "Select Area…" : "Reselect Area…") {
                        model.selectRegion()
                    }
                    .disabled(model.isCapturing)
                }
                .padding(.vertical, 4)
            }
        }
    }
}

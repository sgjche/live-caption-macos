import LiveCaptionCore
import SwiftUI

enum CaptionPanelMode: String, CaseIterable {
    case placement
    case watching

    var title: String {
        switch self {
        case .placement: "Placement"
        case .watching: "Watching"
        }
    }
}

struct CaptionPanelPresentation {
    var current: CaptionHistoryEntry?
    var history: [CaptionHistoryEntry]
    var appearance: CaptionAppearanceConfiguration
    var mode: CaptionPanelMode
    var sourceLayoutDirection: LayoutDirection
    var targetLayoutDirection: LayoutDirection

    static let empty = CaptionPanelPresentation(
        current: nil,
        history: [],
        appearance: CaptionAppearanceConfiguration(),
        mode: .watching,
        sourceLayoutDirection: .leftToRight,
        targetLayoutDirection: .leftToRight
    )
}

struct CaptionPanelView: View {
    let presentation: CaptionPanelPresentation

    var body: some View {
        ZStack {
            if hasVisibleContent || presentation.mode == .placement {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(.black.opacity(presentation.appearance.backgroundOpacity))

                captionContent
                    .padding(presentation.appearance.padding)
            }

            if presentation.mode == .placement {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(.tint.opacity(0.9), lineWidth: 1.5)
            }
        }
        // Column order is always OCR on the left and translation on the right.
        // Each text column still receives its language's natural direction.
        .environment(\.layoutDirection, .leftToRight)
        .tint(LiveCaptionBrand.accent)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Floating translated captions")
    }

    private var captionContent: some View {
        VStack(spacing: max(5, presentation.appearance.padding * 0.45)) {
            columnHeader

            ForEach(presentation.history) { entry in
                captionRow(entry, isCurrent: false)
            }

            if let current = presentation.current {
                captionRow(current, isCurrent: true)
            } else if presentation.mode == .placement {
                previewRow
            }

            if presentation.mode == .placement {
                Label("Drag the background or resize from an edge", systemImage: "arrow.up.left.and.arrow.down.right")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.72))
                    .environment(\.layoutDirection, .leftToRight)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .clipped()
    }

    private var columnHeader: some View {
        HStack(spacing: 12) {
            Text("OCR original")
                .frame(maxWidth: .infinity)
            Rectangle()
                .fill(.white.opacity(0.18))
                .frame(width: 1, height: 12)
            Text("Translation")
                .frame(maxWidth: .infinity)
        }
        .font(.caption2.weight(.semibold))
        .foregroundStyle(.white.opacity(0.58))
    }

    private func captionRow(
        _ entry: CaptionHistoryEntry,
        isCurrent: Bool
    ) -> some View {
        HStack(alignment: .center, spacing: 12) {
            captionText(
                entry.sourceText,
                isCurrent: isCurrent,
                isTranslation: false
            )
            Rectangle()
                .fill(.white.opacity(isCurrent ? 0.30 : 0.16))
                .frame(width: 1)
            captionText(
                entry.translatedText,
                isCurrent: isCurrent,
                isTranslation: true
            )
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var previewRow: some View {
        HStack(alignment: .center, spacing: 12) {
            Text("旅はまだ始まったばかり。")
                .environment(\.layoutDirection, presentation.sourceLayoutDirection)
                .frame(maxWidth: .infinity)
            Rectangle()
                .fill(.white.opacity(0.30))
                .frame(width: 1)
            Text("The journey has only just begun.")
                .environment(\.layoutDirection, presentation.targetLayoutDirection)
                .frame(maxWidth: .infinity)
        }
        .font(.system(
            size: presentation.appearance.fontSize,
            weight: .semibold,
            design: .rounded
        ))
        .foregroundStyle(.white)
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func captionText(
        _ text: String,
        isCurrent: Bool,
        isTranslation: Bool
    ) -> some View {
        Text(text)
            .font(.system(
                size: presentation.appearance.fontSize * (isCurrent ? 1 : 0.78),
                weight: isCurrent ? .semibold : .medium,
                design: .rounded
            ))
            .foregroundStyle(.white.opacity(
                isCurrent ? (isTranslation ? 1 : 0.90) : 0.65
            ))
            .multilineTextAlignment(.center)
            .lineLimit(isCurrent ? 4 : 3)
            .minimumScaleFactor(isCurrent ? 0.65 : 0.72)
            .frame(maxWidth: .infinity)
            .environment(
                \.layoutDirection,
                isTranslation
                    ? presentation.targetLayoutDirection
                    : presentation.sourceLayoutDirection
            )
    }

    private var hasVisibleContent: Bool {
        presentation.current != nil || !presentation.history.isEmpty
    }
}

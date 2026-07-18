import AppKit
import LiveCaptionCore
import SwiftUI

@MainActor
final class CaptionPanelController {
    var onFrameChanged: ((CGRect) -> Void)?

    private let savedFrame: CGRect?
    private var panel: NonactivatingCaptionPanel?
    private var hostingView: NSHostingView<CaptionPanelView>?
    private var presentation = CaptionPanelPresentation.empty
    private var notificationTokens: [NSObjectProtocol] = []

    init(savedFrame: CGRect?) {
        self.savedFrame = savedFrame
    }

    deinit {
        for token in notificationTokens {
            NotificationCenter.default.removeObserver(token)
        }
    }

    func show(mode: CaptionPanelMode) {
        let panel = ensurePanel()
        presentation.mode = mode
        applyMode(mode)
        refreshRootView()
        panel.orderFrontRegardless()
    }

    func hide() {
        panel?.orderOut(nil)
    }

    func update(
        current: CaptionHistoryEntry?,
        history: [CaptionHistoryEntry],
        appearance: CaptionAppearanceConfiguration,
        mode: CaptionPanelMode,
        sourceLayoutDirection: LayoutDirection,
        targetLayoutDirection: LayoutDirection
    ) {
        presentation = CaptionPanelPresentation(
            current: current,
            history: history,
            appearance: appearance,
            mode: mode,
            sourceLayoutDirection: sourceLayoutDirection,
            targetLayoutDirection: targetLayoutDirection
        )
        guard panel != nil else { return }
        applyMode(mode)
        refreshRootView()
    }

    private func ensurePanel() -> NonactivatingCaptionPanel {
        if let panel { return panel }

        let frame = Self.restoredFrame(savedFrame)
        let panel = NonactivatingCaptionPanel(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        let hostingView = NSHostingView(
            rootView: CaptionPanelView(presentation: presentation)
        )
        hostingView.sizingOptions = []
        hostingView.frame = CGRect(origin: .zero, size: frame.size)
        hostingView.autoresizingMask = [.width, .height]
        let contentContainer = NSView(
            frame: CGRect(origin: .zero, size: frame.size)
        )
        contentContainer.autoresizingMask = [.width, .height]
        // Keeping the hosting view inside a plain AppKit container prevents
        // SwiftUI's intrinsic content size from collapsing an empty panel.
        contentContainer.addSubview(hostingView)

        panel.title = "Floating Captions"
        panel.level = .floating
        panel.collectionBehavior = [
            .canJoinAllSpaces,
            .fullScreenAuxiliary,
            .ignoresCycle
        ]
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.isExcludedFromWindowsMenu = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.animationBehavior = .utilityWindow
        panel.isMovableByWindowBackground = true
        panel.minSize = NSSize(width: 480, height: 96)
        panel.contentView = contentContainer
        panel.setFrame(frame, display: false)

        self.panel = panel
        self.hostingView = hostingView
        observeFrameChanges(for: panel)
        applyMode(.watching)
        return panel
    }

    private func applyMode(_ mode: CaptionPanelMode) {
        guard let panel else { return }
        switch mode {
        case .placement:
            panel.ignoresMouseEvents = false
            panel.hasShadow = true
            panel.isMovableByWindowBackground = true
        case .watching:
            panel.ignoresMouseEvents = true
            panel.hasShadow = false
            panel.isMovableByWindowBackground = false
        }
    }

    private func refreshRootView() {
        hostingView?.rootView = CaptionPanelView(presentation: presentation)
    }

    private func observeFrameChanges(for panel: NSPanel) {
        let center = NotificationCenter.default
        notificationTokens.append(
            center.addObserver(
                forName: NSWindow.didMoveNotification,
                object: panel,
                queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.reportFrameChange()
                }
            }
        )
        notificationTokens.append(
            center.addObserver(
                forName: NSWindow.didResizeNotification,
                object: panel,
                queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.reportFrameChange()
                }
            }
        )
    }

    private func reportFrameChange() {
        guard let panel else { return }
        onFrameChanged?(panel.frame)
    }

    private static func restoredFrame(_ savedFrame: CGRect?) -> CGRect {
        if let savedFrame,
           savedFrame.width >= 480,
           savedFrame.height >= 96,
           let screen = NSScreen.screens.max(by: { first, second in
               first.visibleFrame.intersection(savedFrame).area
                   < second.visibleFrame.intersection(savedFrame).area
           }) {
            let visiblePart = screen.visibleFrame.intersection(savedFrame)
            if visiblePart.width >= 80 && visiblePart.height >= 40 {
                return constrained(savedFrame, to: screen.visibleFrame)
            }
        }

        guard let screen = NSScreen.main ?? NSScreen.screens.first else {
            return CGRect(x: 200, y: 160, width: 680, height: 170)
        }
        let visibleFrame = screen.visibleFrame
        let width = min(680, visibleFrame.width * 0.8)
        let height = min(170, visibleFrame.height * 0.25)
        return CGRect(
            x: visibleFrame.midX - width / 2,
            y: visibleFrame.minY + visibleFrame.height * 0.12,
            width: width,
            height: height
        )
    }

    private static func constrained(_ frame: CGRect, to visibleFrame: CGRect) -> CGRect {
        let width = min(frame.width, visibleFrame.width)
        let height = min(frame.height, visibleFrame.height)
        let x = min(
            max(frame.minX, visibleFrame.minX),
            visibleFrame.maxX - width
        )
        let y = min(
            max(frame.minY, visibleFrame.minY),
            visibleFrame.maxY - height
        )
        return CGRect(x: x, y: y, width: width, height: height)
    }
}

private extension CGRect {
    var area: CGFloat { width * height }
}

private final class NonactivatingCaptionPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

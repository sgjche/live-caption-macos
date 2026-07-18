import AppKit

@MainActor
final class CaptureAreaIndicator {
    private var panel: NSPanel?

    func show(region: CaptureRegion) {
        hide()

        let panel = CaptureAreaPanel(
            contentRect: region.globalRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.setFrame(region.globalRect, display: false)
        panel.level = .screenSaver
        panel.collectionBehavior = [
            .canJoinAllSpaces,
            .fullScreenAuxiliary,
            .ignoresCycle,
            .stationary
        ]
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.animationBehavior = .none
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.contentView = CaptureAreaOutlineView(
            frame: NSRect(origin: .zero, size: region.globalRect.size)
        )
        panel.orderFrontRegardless()
        self.panel = panel
    }

    func hide() {
        panel?.orderOut(nil)
        panel?.close()
        panel = nil
    }
}

private final class CaptureAreaPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

private final class CaptureAreaOutlineView: NSView {
    override var isOpaque: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)

        let outlineRect = bounds.insetBy(dx: 1, dy: 1)
        guard outlineRect.width > 0, outlineRect.height > 0 else { return }

        let outline = NSBezierPath(roundedRect: outlineRect, xRadius: 4, yRadius: 4)
        outline.lineWidth = 1.5
        LiveCaptionBrand.accentNSColor.withAlphaComponent(0.78).setStroke()
        outline.stroke()
    }
}

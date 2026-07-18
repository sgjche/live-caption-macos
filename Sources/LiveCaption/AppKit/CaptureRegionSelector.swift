import AppKit
import CoreGraphics

@MainActor
final class CaptureRegionSelector {
    private var panels: [NSPanel] = []
    private var completion: ((CaptureRegion?) -> Void)?

    func begin(completion: @escaping (CaptureRegion?) -> Void) {
        cancel()

        self.completion = completion

        panels = NSScreen.screens.compactMap { screen in
            guard let displayID = screen.displayID else { return nil }

            let panel = SelectionPanel(
                contentRect: screen.frame,
                styleMask: [.borderless],
                backing: .buffered,
                defer: false,
                screen: screen
            )
            panel.setFrame(screen.frame, display: false)
            panel.level = .screenSaver
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            panel.backgroundColor = .clear
            panel.isOpaque = false
            panel.hasShadow = false
            panel.animationBehavior = .none

            let selectionView = SelectionView(frame: NSRect(origin: .zero, size: screen.frame.size))
            selectionView.onCancel = { [weak self] in
                self?.finish(with: nil)
            }
            selectionView.onSelection = { [weak self] localRect in
                let globalRect = CGRect(
                    x: screen.frame.minX + localRect.minX,
                    y: screen.frame.minY + localRect.minY,
                    width: localRect.width,
                    height: localRect.height
                )
                self?.finish(
                    with: CaptureRegion(
                        displayID: displayID,
                        displayName: screen.localizedName,
                        globalRect: globalRect,
                        displayFrame: screen.frame
                    )
                )
            }
            panel.contentView = selectionView
            panel.makeFirstResponder(selectionView)
            return panel
        }

        panels.forEach { $0.orderFrontRegardless() }
        panels.first?.makeKey()
    }

    func cancel() {
        finish(with: nil)
    }

    private func finish(with region: CaptureRegion?) {
        let callback = completion
        completion = nil
        panels.forEach {
            $0.orderOut(nil)
            $0.close()
        }
        panels.removeAll()
        callback?(region)
    }
}

private final class SelectionPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

private final class SelectionView: NSView {
    var onSelection: ((CGRect) -> Void)?
    var onCancel: (() -> Void)?

    private var dragStart: CGPoint?
    private var selectionRect: CGRect = .zero

    override var acceptsFirstResponder: Bool { true }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .crosshair)
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeKey()
        window?.makeFirstResponder(self)
        dragStart = event.locationInWindow
        selectionRect = .zero
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        guard let dragStart else { return }
        selectionRect = Self.standardizedRect(from: dragStart, to: event.locationInWindow)
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        guard let dragStart else { return }
        let finalRect = Self.standardizedRect(from: dragStart, to: event.locationInWindow)
        self.dragStart = nil

        guard finalRect.width >= 20, finalRect.height >= 10 else {
            selectionRect = .zero
            needsDisplay = true
            return
        }

        onSelection?(finalRect)
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 {
            onCancel?()
        } else {
            super.keyDown(with: event)
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)

        let shade = NSBezierPath()
        shade.appendRect(bounds)
        if !selectionRect.isEmpty {
            shade.appendRect(selectionRect)
        }
        shade.windingRule = .evenOdd
        NSColor.black.withAlphaComponent(0.48).setFill()
        shade.fill()

        if !selectionRect.isEmpty {
            let border = NSBezierPath(roundedRect: selectionRect, xRadius: 4, yRadius: 4)
            border.lineWidth = 2
            NSColor.systemYellow.setStroke()
            border.stroke()
        }

        drawInstructions()
    }

    private func drawInstructions() {
        let text = "Drag around the subtitle area • Esc to cancel" as NSString
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 18, weight: .semibold),
            .foregroundColor: NSColor.white,
            .backgroundColor: NSColor.black.withAlphaComponent(0.65)
        ]
        let size = text.size(withAttributes: attributes)
        let point = CGPoint(x: bounds.midX - size.width / 2, y: bounds.maxY - size.height - 44)
        text.draw(at: point, withAttributes: attributes)
    }

    private static func standardizedRect(from start: CGPoint, to end: CGPoint) -> CGRect {
        CGRect(
            x: min(start.x, end.x),
            y: min(start.y, end.y),
            width: abs(end.x - start.x),
            height: abs(end.y - start.y)
        )
    }
}

private extension NSScreen {
    var displayID: CGDirectDisplayID? {
        let key = NSDeviceDescriptionKey("NSScreenNumber")
        return (deviceDescription[key] as? NSNumber)?.uint32Value
    }
}

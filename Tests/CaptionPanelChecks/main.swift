import AppKit
import LiveCaptionCore

@main
struct CaptionPanelChecks {
    @MainActor static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let controller = CaptionPanelController(
            savedFrame: CGRect(x: 300, y: 300, width: 680, height: 170)
        )
        controller.show(mode: .placement)
        guard let panel = app.windows.first(where: { $0.title == "Floating Captions" }),
              let content = panel.contentView else {
            fail("Expected the real floating caption panel")
        }
        defer { controller.hide() }
        content.layoutSubtreeIfNeeded()
        guard !panel.canBecomeKey, !panel.canBecomeMain else {
            fail("Placement must preserve the panel's nonactivating behavior")
        }

        let dragSurface = content.hitTest(CGPoint(x: 100, y: 140))
        for edge in [
            CGPoint(x: 1, y: 85), CGPoint(x: 679, y: 85),
            CGPoint(x: 340, y: 1), CGPoint(x: 340, y: 169)
        ] {
            guard content.hitTest(edge) !== dragSurface else {
                fail("The placement drag surface must leave native resize edges uncovered")
            }
        }
        var reportedFrame: CGRect?
        controller.onFrameChanged = { reportedFrame = $0 }
        // Exercise both empty background and the text/hint area. Use screen
        // coordinates so successive events account for the moving window.
        for point in [CGPoint(x: 100, y: 140), CGPoint(x: 340, y: 70)] {
            let initial = panel.frame
            let start = panel.convertPoint(toScreen: point)
            send(.leftMouseDown, at: start, to: panel)
            send(.leftMouseDragged, at: CGPoint(x: start.x + 20, y: start.y + 10), to: panel)
            send(.leftMouseDragged, at: CGPoint(x: start.x + 60, y: start.y + 30), to: panel)
            send(.leftMouseUp, at: CGPoint(x: start.x + 60, y: start.y + 30), to: panel)
            let expected = initial.offsetBy(dx: 60, dy: 30)
            guard panel.frame == expected else {
                fail("Dragging caption content must move by the pointer delta without resizing: \(panel.frame) != \(expected)")
            }
            guard reportedFrame == panel.frame else {
                fail("Panel movement must report the new frame for persistence")
            }
            send(.leftMouseDragged, at: start, to: panel)
            guard panel.frame == expected else {
                fail("A released drag must not move the panel")
            }
        }
        print("PASS: caption background/text dragging, exact displacement, unchanged size, and frame persistence")

        controller.show(mode: .watching)
        guard panel.ignoresMouseEvents, !panel.isMovable else {
            fail("Watching mode must remain click-through and immovable")
        }
        // Even if watching is enabled during an in-flight drag, that drag must
        // stop. Returning to placement must allow a fresh drag.
        controller.show(mode: .placement)
        let initial = panel.frame
        let start = panel.convertPoint(toScreen: CGPoint(x: 100, y: 85))
        send(.leftMouseDown, at: start, to: panel)
        controller.update(
            current: nil, history: [], appearance: CaptionAppearanceConfiguration(),
            mode: .watching, sourceLayoutDirection: .leftToRight,
            targetLayoutDirection: .leftToRight
        )
        send(.leftMouseDragged, at: CGPoint(x: start.x + 30, y: start.y), to: panel)
        send(.leftMouseUp, at: start, to: panel)
        guard panel.frame == initial else {
            fail("Switching to watching mode must stop an in-flight drag")
        }
        controller.show(mode: .placement)
        send(.leftMouseDown, at: start, to: panel)
        send(.leftMouseDragged, at: CGPoint(x: start.x + 30, y: start.y), to: panel)
        send(.leftMouseUp, at: CGPoint(x: start.x + 30, y: start.y), to: panel)
        guard panel.frame == initial.offsetBy(dx: 30, dy: 0),
              panel.styleMask.contains(.resizable) else {
            fail("Returning to placement must restore dragging and retain native resizing")
        }
        print("PASS: watching-mode click-through, drag cancellation, and placement reentry")
    }

    @MainActor private static func send(
        _ type: NSEvent.EventType, at screenPoint: CGPoint, to panel: NSWindow
    ) {
        guard let event = NSEvent.mouseEvent(
            with: type, location: panel.convertPoint(fromScreen: screenPoint),
            modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: panel.windowNumber, context: nil, eventNumber: 1,
            clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1
        ) else { fail("Could not construct a local test event") }
        panel.sendEvent(event)
    }

    private static func fail(_ message: String) -> Never {
        print("FAIL: \(message)")
        exit(1)
    }
}

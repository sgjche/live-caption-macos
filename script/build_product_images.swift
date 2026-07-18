import AppKit
import Foundation

guard CommandLine.arguments.count == 2 else {
    fputs("usage: build_product_images <repository-root>\n", stderr)
    exit(2)
}

let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let assets = root.appendingPathComponent("docs/assets", isDirectory: true)

func load(_ name: String) throws -> NSImage {
    let url = assets.appendingPathComponent(name)
    guard let image = NSImage(contentsOf: url) else {
        throw CocoaError(.fileReadCorruptFile)
    }
    return image
}

let icon = try load("app-icon.png")
let mainWindow = try load("main-window.png")
let captureFrame = try load("capture-frame.png")
let floatingPanel = try load("floating-panel.png")
let providerContext = try load("provider-context.png")
let settingsWindow = try load("settings-window.png")

let accent = NSColor(calibratedRed: 0.37, green: 0.73, blue: 0.49, alpha: 1)
let backgroundTop = NSColor(calibratedRed: 0.055, green: 0.065, blue: 0.060, alpha: 1)
let backgroundBottom = NSColor(calibratedRed: 0.080, green: 0.110, blue: 0.095, alpha: 1)

func drawBackground(in rect: NSRect) {
    NSGradient(colors: [backgroundBottom, backgroundTop])?.draw(in: rect, angle: 78)

    let glow = NSBezierPath(ovalIn: NSRect(
        x: rect.width * 0.48,
        y: rect.height * 0.15,
        width: rect.width * 0.72,
        height: rect.height * 1.05
    ))
    accent.withAlphaComponent(0.10).setFill()
    glow.fill()
}

func drawImage(_ image: NSImage, in rect: NSRect, shadow: Bool = true) {
    NSGraphicsContext.saveGraphicsState()
    if shadow {
        let imageShadow = NSShadow()
        imageShadow.shadowColor = NSColor.black.withAlphaComponent(0.50)
        imageShadow.shadowBlurRadius = 22
        imageShadow.shadowOffset = NSSize(width: 0, height: -7)
        imageShadow.set()
    }
    image.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1)
    NSGraphicsContext.restoreGraphicsState()
}

func drawText(
    _ text: String,
    at point: NSPoint,
    size: CGFloat,
    weight: NSFont.Weight,
    color: NSColor = .white,
    tracking: CGFloat = 0
) {
    (text as NSString).draw(
        at: point,
        withAttributes: [
            .font: NSFont.systemFont(ofSize: size, weight: weight),
            .foregroundColor: color,
            .kern: tracking,
        ]
    )
}

func drawPill(_ text: String, in rect: NSRect) {
    accent.withAlphaComponent(0.16).setFill()
    NSBezierPath(roundedRect: rect, xRadius: rect.height / 2, yRadius: rect.height / 2).fill()
    drawText(
        text,
        at: NSPoint(x: rect.minX + 15, y: rect.minY + 9),
        size: 12,
        weight: .semibold,
        color: NSColor(calibratedRed: 0.72, green: 0.93, blue: 0.78, alpha: 1),
        tracking: 0.8
    )
}

func render(width: Int, height: Int, output: URL, draw: () -> Void) throws {
    guard let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: width,
        pixelsHigh: height,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: width * 4,
        bitsPerPixel: 32
    ), let context = NSGraphicsContext(bitmapImageRep: bitmap) else {
        throw CocoaError(.fileWriteUnknown)
    }

    bitmap.size = NSSize(width: width, height: height)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    draw()
    context.flushGraphics()
    NSGraphicsContext.restoreGraphicsState()

    guard let png = bitmap.representation(using: .png, properties: [:]) else {
        throw CocoaError(.fileWriteUnknown)
    }
    try png.write(to: output, options: .atomic)
}

try render(
    width: 1280,
    height: 720,
    output: assets.appendingPathComponent("settings.png")
) {
    drawBackground(in: NSRect(x: 0, y: 0, width: 1280, height: 720))
    drawText("Provider, context & appearance", at: NSPoint(x: 44, y: 654), size: 32, weight: .bold)
    drawText(
        "Real Live Caption controls · no tokens or private text",
        at: NSPoint(x: 46, y: 625),
        size: 15,
        weight: .medium,
        color: NSColor.white.withAlphaComponent(0.58)
    )
    drawPill("SOURCE CONTEXT", in: NSRect(x: 44, y: 580, width: 160, height: 32))
    drawPill("KEYCHAIN & APPEARANCE", in: NSRect(x: 760, y: 580, width: 225, height: 32))
    drawImage(providerContext, in: NSRect(x: 42, y: 42, width: 675, height: 549))
    drawImage(settingsWindow, in: NSRect(x: 752, y: 42, width: 493, height: 548))
}

try render(
    width: 1440,
    height: 900,
    output: assets.appendingPathComponent("hero.png")
) {
    drawBackground(in: NSRect(x: 0, y: 0, width: 1440, height: 900))
    drawImage(icon, in: NSRect(x: 68, y: 730, width: 110, height: 110), shadow: true)
    drawText("Live Caption", at: NSPoint(x: 202, y: 786), size: 48, weight: .bold)
    drawText(
        "Screen subtitles, translated while you watch.",
        at: NSPoint(x: 204, y: 748),
        size: 22,
        weight: .medium,
        color: NSColor.white.withAlphaComponent(0.68)
    )
    drawPill("TECHNICAL PREVIEW · macOS 14+ · APPLE SILICON", in: NSRect(x: 1020, y: 780, width: 354, height: 36))

    drawImage(mainWindow, in: NSRect(x: 68, y: 72, width: 720, height: 586))
    drawImage(captureFrame, in: NSRect(x: 842, y: 430, width: 530, height: 312))
    drawImage(settingsWindow, in: NSRect(x: 910, y: 70, width: 300, height: 333))
    drawImage(floatingPanel, in: NSRect(x: 760, y: 272, width: 610, height: 153))
}

try render(
    width: 1280,
    height: 640,
    output: assets.appendingPathComponent("social-preview.png")
) {
    drawBackground(in: NSRect(x: 0, y: 0, width: 1280, height: 640))
    drawImage(mainWindow, in: NSRect(x: 42, y: 42, width: 580, height: 472))
    drawImage(icon, in: NSRect(x: 680, y: 520, width: 90, height: 90))
    drawText("Live Caption", at: NSPoint(x: 792, y: 558), size: 43, weight: .bold)
    drawText(
        "Screen subtitles, translated while you watch.",
        at: NSPoint(x: 794, y: 525),
        size: 17,
        weight: .medium,
        color: NSColor.white.withAlphaComponent(0.66)
    )
    drawImage(captureFrame, in: NSRect(x: 681, y: 195, width: 540, height: 318))
    drawImage(floatingPanel, in: NSRect(x: 667, y: 45, width: 554, height: 139))
}

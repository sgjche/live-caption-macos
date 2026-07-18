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

struct DemoCaption: Decodable {
    let source: String
    let translation: String
}

let demoCaptionURL = root.appendingPathComponent("script/product_demo_caption.json")
let demoCaption = try JSONDecoder().decode(
    DemoCaption.self,
    from: Data(contentsOf: demoCaptionURL)
)

try render(
    width: 1000,
    height: 588,
    output: assets.appendingPathComponent("capture-frame.png")
) {
    let canvas = NSRect(x: 0, y: 0, width: 1000, height: 588)
    let content = NSRect(x: 0, y: 0, width: 1000, height: 560)

    NSGraphicsContext.saveGraphicsState()
    NSBezierPath(roundedRect: canvas, xRadius: 12, yRadius: 12).addClip()

    NSColor(calibratedRed: 0.085, green: 0.105, blue: 0.205, alpha: 1).setFill()
    content.fill()

    NSColor(calibratedWhite: 0.93, alpha: 1).setFill()
    NSRect(x: 0, y: 560, width: 1000, height: 28).fill()
    for x in [15.0, 38.0, 61.0] {
        NSColor(calibratedWhite: 0.72, alpha: 1).setFill()
        NSBezierPath(ovalIn: NSRect(x: x - 6, y: 568, width: 12, height: 12)).fill()
    }

    let title = "Self-Created Subtitle Demo" as NSString
    let titleAttributes: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: 14, weight: .semibold),
        .foregroundColor: NSColor(calibratedWhite: 0.57, alpha: 1),
    ]
    let titleSize = title.size(withAttributes: titleAttributes)
    title.draw(
        at: NSPoint(x: 500 - titleSize.width / 2, y: 567),
        withAttributes: titleAttributes
    )

    drawText(
        "SELF-CREATED DEMO FRAME",
        at: NSPoint(x: 22, y: 526),
        size: 11,
        weight: .bold,
        color: NSColor(calibratedRed: 0.58, green: 0.63, blue: 0.75, alpha: 1),
        tracking: 1.3
    )

    NSColor(calibratedRed: 0.72, green: 0.78, blue: 0.90, alpha: 1).setFill()
    NSBezierPath(ovalIn: NSRect(x: 720, y: 365, width: 88, height: 88)).fill()

    let farMountain = NSBezierPath()
    farMountain.move(to: NSPoint(x: 0, y: 135))
    farMountain.line(to: NSPoint(x: 0, y: 210))
    farMountain.line(to: NSPoint(x: 198, y: 318))
    farMountain.line(to: NSPoint(x: 438, y: 190))
    farMountain.line(to: NSPoint(x: 650, y: 290))
    farMountain.line(to: NSPoint(x: 1000, y: 175))
    farMountain.line(to: NSPoint(x: 1000, y: 135))
    farMountain.close()
    NSColor(calibratedRed: 0.075, green: 0.155, blue: 0.205, alpha: 1).setFill()
    farMountain.fill()

    NSColor(calibratedRed: 0.055, green: 0.065, blue: 0.075, alpha: 1).setFill()
    let buildings: [(CGFloat, CGFloat, CGFloat)] = [
        (70, 48, 28), (157, 48, 50), (244, 48, 73), (331, 48, 36),
        (418, 48, 58), (505, 48, 80), (592, 48, 43), (679, 48, 64),
        (766, 48, 86), (853, 48, 48), (940, 48, 71),
    ]
    for (x, width, height) in buildings {
        NSRect(x: x, y: 135, width: width, height: height).fill()
        NSColor(calibratedRed: 0.80, green: 0.58, blue: 0.29, alpha: 1).setFill()
        for y in stride(from: CGFloat(142), to: 135 + height - 8, by: 19) {
            NSRect(x: x + 9, y: y, width: 10, height: 8).fill()
        }
        NSColor(calibratedRed: 0.055, green: 0.065, blue: 0.075, alpha: 1).setFill()
    }

    let captureArea = NSBezierPath(
        roundedRect: NSRect(x: 150, y: 40, width: 700, height: 108),
        xRadius: 6,
        yRadius: 6
    )
    captureArea.lineWidth = 2
    NSColor(calibratedRed: 0.16, green: 0.58, blue: 0.38, alpha: 0.90).setStroke()
    captureArea.stroke()

    NSColor(calibratedRed: 0.025, green: 0.045, blue: 0.075, alpha: 0.96).setFill()
    NSBezierPath(
        roundedRect: NSRect(x: 212, y: 53, width: 576, height: 62),
        xRadius: 11,
        yRadius: 11
    ).fill()

    let subtitle = demoCaption.source as NSString
    let subtitleAttributes: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: 30, weight: .medium),
        .foregroundColor: NSColor.white,
    ]
    let subtitleSize = subtitle.size(withAttributes: subtitleAttributes)
    subtitle.draw(
        at: NSPoint(x: 500 - subtitleSize.width / 2, y: 67),
        withAttributes: subtitleAttributes
    )

    NSGraphicsContext.restoreGraphicsState()
}

let captureFrame = try load("capture-frame.png")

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

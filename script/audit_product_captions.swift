import AppKit
import Foundation
import Vision

struct DemoCaption: Decodable {
    let source: String
    let translation: String
}

enum AuditError: LocalizedError {
    case unreadableImage(String)
    case missingText(path: String, expected: String, recognized: [String])
    case previewSourceMismatch(String)

    var errorDescription: String? {
        switch self {
        case .unreadableImage(let path):
            "Could not read product image: \(path)"
        case .missingText(let path, let expected, let recognized):
            "\(path) does not contain \(expected). Vision recognized: \(recognized.joined(separator: " | "))"
        case .previewSourceMismatch(let path):
            "\(path) does not use the canonical product demo source and translation"
        }
    }
}

func normalized(_ text: String) -> String {
    text.replacingOccurrences(of: "\\s+", with: "", options: .regularExpression)
}

func recognizedLines(at path: String, language: String) throws -> [String] {
    guard let image = NSImage(contentsOfFile: path),
          let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
        throw AuditError.unreadableImage(path)
    }

    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    request.recognitionLanguages = [language]
    request.usesLanguageCorrection = true
    try VNImageRequestHandler(cgImage: cgImage).perform([request])

    return (request.results ?? []).compactMap { observation in
        observation.topCandidates(1).first?.string
    }
}

func requireText(
    _ expected: String,
    in path: String,
    language: String
) throws {
    let lines = try recognizedLines(at: path, language: language)
    let recognized = normalized(lines.joined(separator: "\n"))
    guard recognized.contains(normalized(expected)) else {
        throw AuditError.missingText(
            path: path,
            expected: expected,
            recognized: lines
        )
    }
}

guard CommandLine.arguments.count == 2 else {
    fputs("usage: audit_product_captions <repository-root>\n", stderr)
    exit(2)
}

let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let demoURL = root.appendingPathComponent("script/product_demo_caption.json")
let demo = try JSONDecoder().decode(DemoCaption.self, from: Data(contentsOf: demoURL))
let assets = root.appendingPathComponent("docs/assets", isDirectory: true)

try requireText(
    demo.source,
    in: assets.appendingPathComponent("capture-frame.png").path,
    language: "ja-JP"
)
try requireText(
    demo.source,
    in: assets.appendingPathComponent("floating-panel.png").path,
    language: "ja-JP"
)
try requireText(
    demo.translation,
    in: assets.appendingPathComponent("floating-panel.png").path,
    language: "en-US"
)

let previewPath = root
    .appendingPathComponent("Sources/LiveCaption/Views/CaptionPanelView.swift")
let previewSource = try String(contentsOf: previewPath, encoding: .utf8)
guard previewSource.contains(demo.source),
      previewSource.contains(demo.translation) else {
    throw AuditError.previewSourceMismatch(previewPath.path)
}

print("PASS: product screenshots and placement preview use one canonical caption pair")

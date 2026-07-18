import Foundation

public enum SubtitleTextNormalizer {
    public static func normalize(lines: [String]) -> String {
        var normalizedLines: [String] = []

        for line in lines {
            let normalized = line
                .precomposedStringWithCanonicalMapping
                .components(separatedBy: .whitespacesAndNewlines)
                .filter { !$0.isEmpty }
                .joined(separator: " ")

            guard !normalized.isEmpty else { continue }
            guard normalizedLines.last != normalized else { continue }
            normalizedLines.append(normalized)
        }

        return normalizedLines.joined(separator: "\n")
    }
}

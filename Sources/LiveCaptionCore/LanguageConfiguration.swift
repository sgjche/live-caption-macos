import Foundation

public struct LanguageConfiguration: Codable, Equatable, Sendable {
    public let sourceIdentifier: String
    public let targetIdentifier: String

    public init(sourceIdentifier: String, targetIdentifier: String) {
        self.sourceIdentifier = sourceIdentifier
        self.targetIdentifier = targetIdentifier
    }

    public var canTranslate: Bool {
        let source = Self.languageIdentity(sourceIdentifier)
        let target = Self.languageIdentity(targetIdentifier)
        guard let sourceCode = source.code,
              let targetCode = target.code else {
            return false
        }
        guard sourceCode == targetCode else { return true }

        if let sourceScript = source.script,
           let targetScript = target.script,
           sourceScript != targetScript {
            return true
        }
        return false
    }

    private static func languageIdentity(
        _ identifier: String
    ) -> (code: String?, script: String?) {
        let language = Locale.Language(identifier: identifier)
        return (
            language.languageCode?.identifier.lowercased(),
            language.script?.identifier.lowercased()
        )
    }
}

public enum TargetLanguageCatalog {
    public static let identifiers: [String] = {
        var identifiers = Set(
            Locale.LanguageCode.isoLanguageCodes
                .map(\.identifier)
                .filter { !$0.isEmpty && $0 != "und" }
        )
        identifiers.insert("zh-Hans")
        identifiers.insert("zh-Hant")
        return identifiers.sorted()
    }()
}

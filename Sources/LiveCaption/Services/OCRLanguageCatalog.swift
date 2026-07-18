import Vision

enum OCRLanguageCatalog {
    static func supportedIdentifiers(for level: VNRequestTextRecognitionLevel) -> [String] {
        let request = VNRecognizeTextRequest()
        request.revision = VNRecognizeTextRequestRevision3
        request.recognitionLevel = level

        return (try? request.supportedRecognitionLanguages()) ?? []
    }
}

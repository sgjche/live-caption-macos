import Vision

enum OCRRecognitionLevel: String, CaseIterable, Identifiable {
    case accurate
    case fast

    var id: Self { self }

    var title: String {
        rawValue.capitalized
    }

    var visionLevel: VNRequestTextRecognitionLevel {
        switch self {
        case .accurate: .accurate
        case .fast: .fast
        }
    }
}

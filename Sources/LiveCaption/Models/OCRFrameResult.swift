struct OCRFrameResult {
    let rawText: String
    let stableText: String?
    let latencyMilliseconds: Double
    let recognizedLineCount: Int
    let averageConfidence: Float
}

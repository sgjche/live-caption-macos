import Foundation

public struct CaptionAppearanceConfiguration: Equatable, Sendable {
    public static let fontSizeRange = 16.0...72.0
    public static let backgroundOpacityRange = 0.2...1.0
    public static let paddingRange = 8.0...32.0

    public static let defaultFontSize = 28.0
    public static let defaultBackgroundOpacity = 0.72
    public static let defaultPadding = 16.0

    public let fontSize: Double
    public let backgroundOpacity: Double
    public let padding: Double

    public init(
        fontSize: Double = defaultFontSize,
        backgroundOpacity: Double = defaultBackgroundOpacity,
        padding: Double = defaultPadding
    ) {
        self.fontSize = Self.clamp(
            fontSize,
            to: Self.fontSizeRange,
            fallback: Self.defaultFontSize
        )
        self.backgroundOpacity = Self.clamp(
            backgroundOpacity,
            to: Self.backgroundOpacityRange,
            fallback: Self.defaultBackgroundOpacity
        )
        self.padding = Self.clamp(
            padding,
            to: Self.paddingRange,
            fallback: Self.defaultPadding
        )
    }

    private static func clamp(
        _ value: Double,
        to range: ClosedRange<Double>,
        fallback: Double
    ) -> Double {
        guard value.isFinite else { return fallback }
        return min(max(value, range.lowerBound), range.upperBound)
    }
}

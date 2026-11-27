import CoreGraphics
import Foundation

public final class PreferencesStore {
    private enum Key {
        static let providerPreset = "translation.providerPreset"
        static let sourceLanguage = "translation.sourceLanguage"
        static let targetLanguage = "translation.targetLanguage"
        static let recognitionLevel = "ocr.recognitionLevel"
        static let reducesBackgroundText = "ocr.reducesBackgroundText"
        static let framesPerSecond = "ocr.framesPerSecond"
        static let confirmationFrames = "ocr.confirmationFrames"
        static let translationBufferCapacity = "translation.bufferCapacity"
        static let translationSourceContextCount = "translation.sourceContextCount"
        static let captionHistoryLimit = "caption.historyLimit"
        static let captionFontSize = "caption.fontSize"
        static let captionBackgroundOpacity = "caption.backgroundOpacity"
        static let captionPadding = "caption.padding"
        static let captionPanelFrame = "caption.panelFrame"

        static func endpoint(_ preset: ProviderPreset) -> String {
            "translation.endpoint.\(preset.rawValue)"
        }

        static func selectedModel(_ preset: ProviderPreset) -> String {
            "translation.selectedModel.\(preset.rawValue)"
        }
    }

    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        defaults.register(defaults: [
            Key.providerPreset: ProviderPreset.ollama.rawValue,
            Key.sourceLanguage: "ja-JP",
            Key.targetLanguage: "en",
            Key.recognitionLevel: "accurate",
            Key.reducesBackgroundText: true,
            Key.framesPerSecond: SubtitleCaptureTuning.defaultFramesPerSecond,
            Key.confirmationFrames: SubtitleCaptureTuning.defaultConfirmationFrames,
            Key.translationBufferCapacity: TranslationBufferConfiguration.defaultCapacity,
            Key.translationSourceContextCount: TranslationSourceContextConfiguration.defaultPreviousCaptionCount,
            Key.captionHistoryLimit: CaptionHistoryConfiguration.defaultHistoryLimit,
            Key.captionFontSize: CaptionAppearanceConfiguration.defaultFontSize,
            Key.captionBackgroundOpacity: CaptionAppearanceConfiguration.defaultBackgroundOpacity,
            Key.captionPadding: CaptionAppearanceConfiguration.defaultPadding
        ])
    }

    public var providerPreset: ProviderPreset {
        get {
            ProviderPreset(rawValue: defaults.string(forKey: Key.providerPreset) ?? "")
                ?? .ollama
        }
        set { defaults.set(newValue.rawValue, forKey: Key.providerPreset) }
    }

    public var sourceLanguageIdentifier: String {
        get { defaults.string(forKey: Key.sourceLanguage) ?? "ja-JP" }
        set { defaults.set(newValue, forKey: Key.sourceLanguage) }
    }

    public var targetLanguageIdentifier: String {
        get { defaults.string(forKey: Key.targetLanguage) ?? "en" }
        set { defaults.set(newValue, forKey: Key.targetLanguage) }
    }

    public var recognitionLevelIdentifier: String {
        get { defaults.string(forKey: Key.recognitionLevel) ?? "accurate" }
        set { defaults.set(newValue, forKey: Key.recognitionLevel) }
    }

    public var reducesBackgroundText: Bool {
        get { defaults.bool(forKey: Key.reducesBackgroundText) }
        set { defaults.set(newValue, forKey: Key.reducesBackgroundText) }
    }

    public var framesPerSecond: Int {
        get {
            SubtitleCaptureTuning(
                framesPerSecond: defaults.integer(forKey: Key.framesPerSecond),
                confirmationFrames: confirmationFrames
            ).framesPerSecond
        }
        set { defaults.set(newValue, forKey: Key.framesPerSecond) }
    }

    public var confirmationFrames: Int {
        get {
            SubtitleCaptureTuning(
                framesPerSecond: framesPerSecondValue,
                confirmationFrames: defaults.integer(forKey: Key.confirmationFrames)
            ).confirmationFrames
        }
        set { defaults.set(newValue, forKey: Key.confirmationFrames) }
    }

    public var translationBufferCapacity: Int {
        get {
            TranslationBufferConfiguration(
                capacity: defaults.integer(forKey: Key.translationBufferCapacity)
            ).capacity
        }
        set {
            defaults.set(
                TranslationBufferConfiguration(capacity: newValue).capacity,
                forKey: Key.translationBufferCapacity
            )
        }
    }

    public var translationSourceContextCount: Int {
        get {
            TranslationSourceContextConfiguration(
                previousCaptionCount: defaults.integer(
                    forKey: Key.translationSourceContextCount
                )
            ).previousCaptionCount
        }
        set {
            defaults.set(
                TranslationSourceContextConfiguration(
                    previousCaptionCount: newValue
                ).previousCaptionCount,
                forKey: Key.translationSourceContextCount
            )
        }
    }

    public var captionHistoryLimit: Int {
        get {
            CaptionHistoryConfiguration(
                historyLimit: defaults.integer(forKey: Key.captionHistoryLimit)
            ).historyLimit
        }
        set {
            defaults.set(
                CaptionHistoryConfiguration(historyLimit: newValue).historyLimit,
                forKey: Key.captionHistoryLimit
            )
        }
    }

    public var captionFontSize: Double {
        get { captionAppearanceConfiguration.fontSize }
        set {
            defaults.set(
                CaptionAppearanceConfiguration(fontSize: newValue).fontSize,
                forKey: Key.captionFontSize
            )
        }
    }

    public var captionBackgroundOpacity: Double {
        get { captionAppearanceConfiguration.backgroundOpacity }
        set {
            defaults.set(
                CaptionAppearanceConfiguration(
                    backgroundOpacity: newValue
                ).backgroundOpacity,
                forKey: Key.captionBackgroundOpacity
            )
        }
    }

    public var captionPadding: Double {
        get { captionAppearanceConfiguration.padding }
        set {
            defaults.set(
                CaptionAppearanceConfiguration(padding: newValue).padding,
                forKey: Key.captionPadding
            )
        }
    }

    public var captionAppearanceConfiguration: CaptionAppearanceConfiguration {
        CaptionAppearanceConfiguration(
            fontSize: defaults.double(forKey: Key.captionFontSize),
            backgroundOpacity: defaults.double(forKey: Key.captionBackgroundOpacity),
            padding: defaults.double(forKey: Key.captionPadding)
        )
    }

    public var captionPanelFrame: CGRect? {
        get {
            guard let values = defaults.dictionary(forKey: Key.captionPanelFrame),
                  let x = (values["x"] as? NSNumber)?.doubleValue,
                  let y = (values["y"] as? NSNumber)?.doubleValue,
                  let width = (values["width"] as? NSNumber)?.doubleValue,
                  let height = (values["height"] as? NSNumber)?.doubleValue,
                  x.isFinite,
                  y.isFinite,
                  width.isFinite,
                  height.isFinite,
                  width > 0,
                  height > 0 else {
                return nil
            }
            return CGRect(x: x, y: y, width: width, height: height)
        }
        set {
            guard let newValue,
                  newValue.origin.x.isFinite,
                  newValue.origin.y.isFinite,
                  newValue.width.isFinite,
                  newValue.height.isFinite,
                  newValue.width > 0,
                  newValue.height > 0 else {
                defaults.removeObject(forKey: Key.captionPanelFrame)
                return
            }
            defaults.set(
                [
                    "x": Double(newValue.origin.x),
                    "y": Double(newValue.origin.y),
                    "width": Double(newValue.width),
                    "height": Double(newValue.height)
                ],
                forKey: Key.captionPanelFrame
            )
        }
    }

    public func endpoint(for preset: ProviderPreset) -> String {
        let key = Key.endpoint(preset)
        guard let stored = defaults.string(forKey: key) else {
            return preset.defaultBaseURL.absoluteString
        }
        guard let endpoint = try? ProviderEndpoint(rawValue: stored) else {
            defaults.removeObject(forKey: key)
            return preset.defaultBaseURL.absoluteString
        }

        let normalized = endpoint.baseURL.absoluteString
        if stored != normalized {
            defaults.set(normalized, forKey: key)
        }
        return normalized
    }

    @discardableResult
    public func setEndpoint(_ endpoint: String, for preset: ProviderPreset) -> Bool {
        guard let normalized = try? ProviderEndpoint(rawValue: endpoint) else {
            return false
        }
        defaults.set(normalized.baseURL.absoluteString, forKey: Key.endpoint(preset))
        return true
    }

    public func selectedModel(for preset: ProviderPreset) -> String? {
        guard let model = defaults.string(forKey: Key.selectedModel(preset)),
              !model.isEmpty else {
            return nil
        }
        if preset == .groq,
           model == "qwen/qwen3.6-27b",
           let replacement = preset.defaultModelID {
            defaults.set(replacement, forKey: Key.selectedModel(preset))
            return replacement
        }
        return model
    }

    public func setSelectedModel(_ model: String?, for preset: ProviderPreset) {
        if let model, !model.isEmpty {
            defaults.set(model, forKey: Key.selectedModel(preset))
        } else {
            defaults.removeObject(forKey: Key.selectedModel(preset))
        }
    }

    private var framesPerSecondValue: Int {
        let value = defaults.integer(forKey: Key.framesPerSecond)
        return value == 0 ? SubtitleCaptureTuning.defaultFramesPerSecond : value
    }
}

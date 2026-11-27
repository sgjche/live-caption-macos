import CoreGraphics
import Darwin
import Foundation
import LiveCaptionCore

private func fail(_ message: String) -> Never {
    print("FAIL: \(message)")
    exit(1)
}

let displayFrame = CGRect(x: -1_920, y: 0, width: 1_920, height: 1_080)
let selection = CGRect(x: -1_720, y: 100, width: 800, height: 100)
let expected = CGRect(x: 200, y: 880, width: 800, height: 100)

let sourceRect = CaptureRegionCoordinateConverter.sourceRect(
    selection: selection,
    displayFrame: displayFrame
)

guard sourceRect == expected else {
    fail("Expected source rect \(expected), got \(sourceRect)")
}

print("PASS: coordinate conversion")

let normalizedText = SubtitleTextNormalizer.normalize(
    lines: ["  こんにちは　世界  ", "", "次の 行", "次の   行"]
)
let expectedText = "こんにちは 世界\n次の 行"

guard normalizedText == expectedText else {
    fail("Expected normalized text \(expectedText.debugDescription), got \(normalizedText.debugDescription)")
}

print("PASS: subtitle text normalization")

var stabilizer = SubtitleStabilizer(requiredConsecutiveMatches: 2)

guard stabilizer.observe("字幕です") == nil else {
    fail("First observation must remain a candidate")
}
guard stabilizer.observe("字幕です") == "字幕です" else {
    fail("Second matching observation must emit the stable subtitle")
}
guard stabilizer.observe("字幕です") == nil else {
    fail("Already-emitted text must not be emitted again")
}
guard stabilizer.observe("次の字幕") == nil else {
    fail("Changed text must begin a new candidate")
}
guard stabilizer.observe("次の字幕") == "次の字幕" else {
    fail("The next repeated candidate must emit independently")
}

print("PASS: subtitle stabilization and deduplication")

var reappearanceStabilizer = SubtitleStabilizer(requiredConsecutiveMatches: 2)
_ = reappearanceStabilizer.observe("繰り返す字幕")
guard reappearanceStabilizer.observe("繰り返す字幕") == "繰り返す字幕" else {
    fail("Initial repeated subtitle must become stable")
}
guard reappearanceStabilizer.observe("") == nil else {
    fail("A single blank frame must not clear a subtitle")
}
guard reappearanceStabilizer.observe("") == "" else {
    fail("Two blank frames must emit one clear event")
}
_ = reappearanceStabilizer.observe("繰り返す字幕")
guard reappearanceStabilizer.observe("繰り返す字幕") == "繰り返す字幕" else {
    fail("The same subtitle must emit again after a stable blank interval")
}

print("PASS: blank subtitle clearing and later reappearance")

var briefSubtitleStabilizer = SubtitleStabilizer()
guard briefSubtitleStabilizer.observe("短く表示される字幕") == nil else {
    fail("The first subtitle frame must remain a candidate")
}
guard briefSubtitleStabilizer.observe("短く表示される字幕") == "短く表示される字幕" else {
    fail("Two matching frames must preserve a briefly displayed subtitle")
}

print("PASS: brief subtitle confirmation")

let responsiveTuning = SubtitleCaptureTuning(
    framesPerSecond: 8,
    confirmationFrames: 1
)
guard responsiveTuning.estimatedConfirmationDelayMilliseconds == 0 else {
    fail("One-frame confirmation must have no additional sampling delay")
}

let cleanerTuning = SubtitleCaptureTuning(
    framesPerSecond: 4,
    confirmationFrames: 3
)
guard cleanerTuning.estimatedConfirmationDelayMilliseconds == 500 else {
    fail("Three confirmations at 4 FPS must span about 500 ms")
}

let clampedTuning = SubtitleCaptureTuning(
    framesPerSecond: 99,
    confirmationFrames: 0
)
guard clampedTuning.framesPerSecond == 8,
      clampedTuning.confirmationFrames == 1 else {
    fail("Capture tuning must remain inside the supported slider ranges")
}

var adjustableStabilizer = SubtitleStabilizer(
    requiredConsecutiveMatches: cleanerTuning.confirmationFrames
)
guard adjustableStabilizer.observe("調整可能な字幕") == nil,
      adjustableStabilizer.observe("調整可能な字幕") == nil,
      adjustableStabilizer.observe("調整可能な字幕") == "調整可能な字幕" else {
    fail("The stabilizer must honor the selected confirmation-frame count")
}

print("PASS: adjustable subtitle capture tuning")

var diagnosticsLimiter = OCRDiagnosticsRefreshLimiter()
guard diagnosticsLimiter.delayBeforeNextPublication(at: 0) == 0 else {
    fail("The first OCR diagnostic update must publish immediately")
}
diagnosticsLimiter.recordPublication(at: 0)
guard diagnosticsLimiter.delayBeforeNextPublication(at: 125_000_000) == 275_000_000 else {
    fail("High-rate OCR diagnostics must be coalesced to a stable UI refresh interval")
}
diagnosticsLimiter.recordPublication(at: 400_000_000)
guard diagnosticsLimiter.delayBeforeNextPublication(at: 800_000_000) == 0 else {
    fail("OCR diagnostics must become publishable again after the refresh interval")
}

print("PASS: bounded OCR diagnostic presentation rate")

let noisyLines = [
    SubtitleLineCandidate(
        text: "背景の看板",
        confidence: 0.92,
        boundingBox: CGRect(x: 0.04, y: 0.76, width: 0.16, height: 0.04)
    ),
    SubtitleLineCandidate(
        text: "これは字幕です",
        confidence: 0.88,
        boundingBox: CGRect(x: 0.18, y: 0.30, width: 0.64, height: 0.16)
    ),
    SubtitleLineCandidate(
        text: "二行目の字幕です",
        confidence: 0.84,
        boundingBox: CGRect(x: 0.22, y: 0.10, width: 0.56, height: 0.15)
    ),
    SubtitleLineCandidate(
        text: "不安定な誤認識",
        confidence: 0.24,
        boundingBox: CGRect(x: 0.62, y: 0.72, width: 0.24, height: 0.08)
    )
]

let filteredLines = SubtitleLineFilter.selectSubtitleLines(from: noisyLines)
guard filteredLines.map(\.text) == ["これは字幕です", "二行目の字幕です"] else {
    fail("Expected the subtitle-sized lines, got \(filteredLines.map(\.text))")
}

let unfilteredLines = SubtitleLineFilter.selectSubtitleLines(
    from: noisyLines,
    isEnabled: false
)
guard unfilteredLines == noisyLines else {
    fail("Disabling background-text reduction must preserve the input lines")
}

print("PASS: background-text reduction")

let largeBackgroundLines = [
    SubtitleLineCandidate(
        text: "LARGE BACKGROUND SIGN",
        confidence: 0.96,
        boundingBox: CGRect(x: 0.02, y: 0.68, width: 0.82, height: 0.24)
    ),
    SubtitleLineCandidate(
        text: "中央の字幕",
        confidence: 0.82,
        boundingBox: CGRect(x: 0.24, y: 0.37, width: 0.52, height: 0.11)
    ),
    SubtitleLineCandidate(
        text: "背景より小さくても残す",
        confidence: 0.80,
        boundingBox: CGRect(x: 0.20, y: 0.20, width: 0.60, height: 0.11)
    )
]

let linesBesideLargeSign = SubtitleLineFilter.selectSubtitleLines(from: largeBackgroundLines)
guard linesBesideLargeSign.map(\.text) == ["中央の字幕", "背景より小さくても残す"] else {
    fail("A large off-center sign must not displace the subtitle block")
}

let threeLineSubtitle = [
    SubtitleLineCandidate(
        text: "一行目",
        confidence: 0.86,
        boundingBox: CGRect(x: 0.25, y: 0.48, width: 0.50, height: 0.10)
    ),
    SubtitleLineCandidate(
        text: "二行目",
        confidence: 0.88,
        boundingBox: CGRect(x: 0.22, y: 0.34, width: 0.56, height: 0.10)
    ),
    SubtitleLineCandidate(
        text: "三行目",
        confidence: 0.84,
        boundingBox: CGRect(x: 0.26, y: 0.20, width: 0.48, height: 0.10)
    )
]

guard SubtitleLineFilter.selectSubtitleLines(from: threeLineSubtitle) == threeLineSubtitle else {
    fail("A coherent three-line subtitle must not be truncated")
}

print("PASS: subtitle block selection")

let japaneseToEnglish = LanguageConfiguration(
    sourceIdentifier: "ja-JP",
    targetIdentifier: "en"
)
guard japaneseToEnglish.canTranslate else {
    fail("Japanese to English must be a valid translation pair")
}
guard !LanguageConfiguration(
    sourceIdentifier: "en-US",
    targetIdentifier: "en"
).canTranslate else {
    fail("Matching base languages must not be translated")
}
guard LanguageConfiguration(
    sourceIdentifier: "zh-Hans",
    targetIdentifier: "zh-Hant"
).canTranslate,
LanguageConfiguration(
    sourceIdentifier: "zh-Hant",
    targetIdentifier: "zh-Hans"
).canTranslate else {
    fail("Explicitly different Chinese scripts must remain translatable")
}
guard TargetLanguageCatalog.identifiers.contains("en"),
      TargetLanguageCatalog.identifiers.contains("ja"),
      TargetLanguageCatalog.identifiers.contains("zh-Hans"),
      TargetLanguageCatalog.identifiers.contains("zh-Hant") else {
    fail("The multilingual target catalog must include the primary and Chinese script targets")
}

guard ProviderPreset.ollama.defaultBaseURL.absoluteString == "http://127.0.0.1:11434/v1",
      ProviderPreset.lmStudio.defaultBaseURL.absoluteString == "http://127.0.0.1:1234/v1",
      ProviderPreset.groq.defaultBaseURL.absoluteString == "https://api.groq.com/openai/v1",
      ProviderPreset.groq.defaultModelID == "qwen/qwen3.8-27b",
      ProviderPreset.groq.requiresBearerToken,
      ProviderPreset.groq.isCloudHosted,
      !ProviderPreset.ollama.requiresBearerToken,
      !ProviderPreset.ollama.isCloudHosted,
      ProviderPreset.ollama.defaultModelID == nil else {
    fail("Provider presets must expose the approved endpoints and hosting requirements")
}

guard let providerEndpoint = try? ProviderEndpoint(
    rawValue: "http://127.0.0.1:11434/v1///"
) else {
    fail("A valid local provider endpoint must be accepted")
}
guard providerEndpoint.baseURL.absoluteString == "http://127.0.0.1:11434/v1",
      providerEndpoint.modelsURL.absoluteString == "http://127.0.0.1:11434/v1/models",
      providerEndpoint.chatCompletionsURL.absoluteString == "http://127.0.0.1:11434/v1/chat/completions" else {
    fail("Provider endpoint paths must be normalized without losing the /v1 base path")
}
guard let equivalentEndpoint = try? ProviderEndpoint(
    rawValue: "HTTP://LOCALHOST:80/v1/"
),
equivalentEndpoint.baseURL.absoluteString == "http://localhost/v1",
equivalentEndpoint.keychainAccount == "http://localhost/v1",
equivalentEndpoint.keychainAccount == (try? ProviderEndpoint(
    rawValue: "http://localhost/v1"
))?.keychainAccount else {
    fail("Equivalent endpoint spellings must share one normalized token identity")
}
guard (try? ProviderEndpoint(rawValue: "file:///tmp/provider")) == nil else {
    fail("Non-HTTP provider endpoints must be rejected")
}
guard (try? ProviderEndpoint(rawValue: "http://user:secret@127.0.0.1:11434/v1")) == nil else {
    fail("Provider URLs must reject embedded credentials")
}

print("PASS: translation language and provider configuration")

let historySession = UUID()
let firstCompletedCaption = CaptionTranslationItem(
    sessionID: historySession,
    sequence: 1,
    sourceText: "最初の字幕",
    translatedText: "First caption",
    latencyMilliseconds: 820,
    state: .translated
)
let secondCompletedCaption = CaptionTranslationItem(
    sessionID: historySession,
    sequence: 2,
    sourceText: "次の字幕",
    translatedText: "Next caption",
    latencyMilliseconds: 910,
    state: .translated
)

var captionHistory = CaptionHistoryStore(historyLimit: 1)
captionHistory.observe([firstCompletedCaption])
guard captionHistory.current?.translatedText == "First caption",
      captionHistory.current?.sourceText == "最初の字幕",
      captionHistory.history.isEmpty else {
    fail("The current floating caption must retain both OCR source and translation")
}

captionHistory.observe([firstCompletedCaption, secondCompletedCaption])
guard captionHistory.current?.translatedText == "Next caption",
      captionHistory.current?.sourceText == "次の字幕",
      captionHistory.history.map(\.translatedText) == ["First caption"] else {
    fail("A new completion must move the previous current caption into bounded history")
}

captionHistory.observe([firstCompletedCaption, secondCompletedCaption])
guard captionHistory.history.count == 1 else {
    fail("Repeated translation snapshots must not duplicate caption history")
}

captionHistory.setHistoryLimit(0)
guard captionHistory.current?.translatedText == "Next caption",
      captionHistory.history.isEmpty else {
    fail("Disabling history must retain the current translated caption")
}

captionHistory.reset()
guard captionHistory.current == nil,
      captionHistory.history.isEmpty else {
    fail("Starting a new session must be able to clear all temporary caption memory")
}

print("PASS: memory-only completed-caption history")

let defaultSourceContext = TranslationSourceContextConfiguration()
guard defaultSourceContext.previousCaptionCount == 2,
      TranslationSourceContextConfiguration(previousCaptionCount: -1).previousCaptionCount == 0,
      TranslationSourceContextConfiguration(previousCaptionCount: 99).previousCaptionCount == 3 else {
    fail("Source-caption context must default to two and clamp to Off through three")
}

var sourceContextTracker = TranslationSourceContextTracker(
    gapResetIntervalNanoseconds: 8_000_000_000
)
guard sourceContextTracker.observeConfirmedCaption(
    "最初の字幕",
    at: 0,
    configuration: defaultSourceContext
).isEmpty,
sourceContextTracker.observeConfirmedCaption(
    "次の字幕",
    at: 1_000_000_000,
    configuration: defaultSourceContext
) == ["最初の字幕"],
sourceContextTracker.observeConfirmedCaption(
    "現在の字幕",
    at: 2_000_000_000,
    configuration: defaultSourceContext
) == ["最初の字幕", "次の字幕"] else {
    fail("Confirmed source captions must become bounded context in chronological order")
}

sourceContextTracker.markStableBlank(at: 3_000_000_000)
guard sourceContextTracker.observeConfirmedCaption(
    "短い間の後",
    at: 10_999_999_999,
    configuration: defaultSourceContext
) == ["次の字幕", "現在の字幕"] else {
    fail("A short subtitle gap must preserve recent source context")
}

sourceContextTracker.markStableBlank(at: 11_000_000_000)
guard sourceContextTracker.observeConfirmedCaption(
    "長い間の後",
    at: 19_000_000_000,
    configuration: defaultSourceContext
).isEmpty else {
    fail("An eight-second stable blank must clear source context")
}

sourceContextTracker.reset()
guard sourceContextTracker.observeConfirmedCaption(
    "新しいセッション",
    at: 20_000_000_000,
    configuration: TranslationSourceContextConfiguration(previousCaptionCount: 0)
).isEmpty else {
    fail("A session or configuration reset and the Off setting must send no context")
}

print("PASS: bounded source-caption translation context")

let preferencesSuite = "com.jc.LiveCaption.CoreChecks.\(UUID().uuidString)"
guard let isolatedDefaults = UserDefaults(suiteName: preferencesSuite) else {
    fail("Expected an isolated UserDefaults suite")
}
isolatedDefaults.removePersistentDomain(forName: preferencesSuite)

let preferences = PreferencesStore(defaults: isolatedDefaults)
guard preferences.providerPreset == .ollama,
      preferences.sourceLanguageIdentifier == "ja-JP",
      preferences.targetLanguageIdentifier == "en",
      preferences.translationBufferCapacity == 3,
      preferences.translationSourceContextCount == 2,
      preferences.captionHistoryLimit == 3,
      preferences.captionFontSize == 28,
      preferences.captionBackgroundOpacity == 0.72,
      preferences.captionPadding == 16,
      preferences.captionPanelFrame == nil,
      preferences.framesPerSecond == 4,
      preferences.confirmationFrames == 2,
      preferences.reducesBackgroundText else {
    fail("Translation preferences must expose the approved defaults")
}

preferences.providerPreset = .lmStudio
preferences.sourceLanguageIdentifier = "fr"
preferences.targetLanguageIdentifier = "de"
preferences.framesPerSecond = 7
preferences.confirmationFrames = 3
preferences.translationBufferCapacity = 5
preferences.translationSourceContextCount = 3
preferences.captionHistoryLimit = 6
preferences.captionFontSize = 36
preferences.captionBackgroundOpacity = 0.6
preferences.captionPadding = 20
preferences.captionPanelFrame = CGRect(x: -720, y: 120, width: 640, height: 180)
preferences.reducesBackgroundText = false
guard preferences.setEndpoint("HTTP://192.168.1.10:1234/v1/", for: .lmStudio),
      !preferences.setEndpoint("http://user:secret@192.168.1.10:1234/v1", for: .lmStudio) else {
    fail("Preferences must persist only validated, credential-free endpoints")
}
preferences.setSelectedModel("local-translator", for: .lmStudio)
guard preferences.setEndpoint("HTTPS://API.GROQ.COM:443/openai/v1/", for: .groq) else {
    fail("Preferences must accept the Groq HTTPS endpoint")
}
preferences.setSelectedModel("qwen/qwen3.6-27b", for: .groq)
guard preferences.selectedModel(for: .groq) == "qwen/qwen3.8-27b",
      isolatedDefaults.string(forKey: "translation.selectedModel.groq") == "qwen/qwen3.8-27b" else {
    fail("The retired Groq Qwen selection must migrate to Qwen 3.8 and persist")
}
preferences.setSelectedModel("qwen/qwen3.6-27b", for: .custom)
guard preferences.selectedModel(for: .custom) == "qwen/qwen3.6-27b" else {
    fail("Groq model migration must not change custom endpoint selections")
}
preferences.setSelectedModel("groq-translator", for: .groq)

let legacyOllamaEndpointKey = "translation.endpoint.ollama"
isolatedDefaults.set("HTTP://LOCALHOST:80/v1/", forKey: legacyOllamaEndpointKey)
guard preferences.endpoint(for: .ollama) == "http://localhost/v1",
      isolatedDefaults.string(forKey: legacyOllamaEndpointKey) == "http://localhost/v1" else {
    fail("Legacy valid endpoints must be normalized when preferences are read")
}

let legacyCustomEndpointKey = "translation.endpoint.custom"
isolatedDefaults.set(
    "http://user:secret@127.0.0.1:8000/v1",
    forKey: legacyCustomEndpointKey
)
guard preferences.endpoint(for: .custom) == ProviderPreset.custom.defaultBaseURL.absoluteString,
      isolatedDefaults.object(forKey: legacyCustomEndpointKey) == nil else {
    fail("Legacy credential-bearing endpoints must be removed on read")
}

let reloadedPreferences = PreferencesStore(defaults: isolatedDefaults)
guard reloadedPreferences.providerPreset == .lmStudio,
      reloadedPreferences.sourceLanguageIdentifier == "fr",
      reloadedPreferences.targetLanguageIdentifier == "de",
      reloadedPreferences.translationBufferCapacity == 5,
      reloadedPreferences.translationSourceContextCount == 3,
      reloadedPreferences.captionHistoryLimit == 6,
      reloadedPreferences.captionFontSize == 36,
      reloadedPreferences.captionBackgroundOpacity == 0.6,
      reloadedPreferences.captionPadding == 20,
      reloadedPreferences.captionPanelFrame == CGRect(
        x: -720,
        y: 120,
        width: 640,
        height: 180
      ),
      reloadedPreferences.framesPerSecond == 7,
      reloadedPreferences.confirmationFrames == 3,
      !reloadedPreferences.reducesBackgroundText,
      reloadedPreferences.endpoint(for: .lmStudio) == "http://192.168.1.10:1234/v1",
      reloadedPreferences.selectedModel(for: .lmStudio) == "local-translator",
      reloadedPreferences.endpoint(for: .groq) == "https://api.groq.com/openai/v1",
      reloadedPreferences.selectedModel(for: .groq) == "groq-translator" else {
    fail("Translation preferences must survive store reconstruction")
}

isolatedDefaults.set(0, forKey: "translation.bufferCapacity")
guard preferences.translationBufferCapacity == 2 else {
    fail("Translation buffer preferences must clamp values below the supported range")
}
isolatedDefaults.set(99, forKey: "translation.bufferCapacity")
guard preferences.translationBufferCapacity == 5 else {
    fail("Translation buffer preferences must clamp values above the supported range")
}
isolatedDefaults.set(-1, forKey: "translation.sourceContextCount")
guard preferences.translationSourceContextCount == 0 else {
    fail("Translation source context must clamp values below Off")
}
isolatedDefaults.set(99, forKey: "translation.sourceContextCount")
guard preferences.translationSourceContextCount == 3 else {
    fail("Translation source context must clamp values above three captions")
}
isolatedDefaults.set(99, forKey: "caption.historyLimit")
isolatedDefaults.set(4, forKey: "caption.fontSize")
isolatedDefaults.set(2, forKey: "caption.backgroundOpacity")
isolatedDefaults.set(-5, forKey: "caption.padding")
guard preferences.captionHistoryLimit == 20,
      preferences.captionFontSize == 16,
      preferences.captionBackgroundOpacity == 1,
      preferences.captionPadding == 8 else {
    fail("Floating caption preferences must remain inside their supported ranges")
}
isolatedDefaults.removePersistentDomain(forName: preferencesSuite)

let keychain = KeychainStore(
    service: "com.jc.LiveCaption.CoreChecks.\(UUID().uuidString)"
)
let keychainAccount = providerEndpoint.keychainAccount
do {
    try keychain.deleteToken(account: keychainAccount)
    try keychain.saveToken("first-token", account: keychainAccount)
    guard try keychain.loadToken(account: keychainAccount) == "first-token" else {
        fail("A saved provider token must be readable")
    }
    try keychain.saveToken("updated-token", account: keychainAccount)
    guard try keychain.loadToken(account: keychainAccount) == "updated-token" else {
        fail("Saving a provider token again must update it")
    }
    try keychain.deleteToken(account: keychainAccount)
    guard try keychain.loadToken(account: keychainAccount) == nil else {
        fail("A deleted provider token must no longer be readable")
    }
} catch {
    fail("Keychain token round trip failed: \(error.localizedDescription)")
}

print("PASS: translation preferences, buffer, and Keychain token storage")

let soakMetricsSnapshot = SoakMetricsSnapshot(
    timestamp: Date(timeIntervalSince1970: 0),
    elapsedSeconds: 30,
    cpuPercent: 24.5,
    residentMemoryMegabytes: 128,
    mainActorDelayMilliseconds: 3.2,
    isCapturing: true,
    ocrLatencyMilliseconds: 42,
    translationLatencyMilliseconds: nil,
    queueDepth: 2,
    skippedCaptions: 1
)
let expectedSoakHeader = "timestamp_utc,elapsed_seconds,cpu_percent,resident_memory_mb,main_actor_delay_ms,is_capturing,ocr_latency_ms,translation_latency_ms,queue_depth,skipped_captions"
let expectedSoakRow = "1970-01-01T00:00:00Z,30.0,24.5,128.0,3.2,1,42.0,,2,1"
guard SoakMetricsSnapshot.csvHeader == expectedSoakHeader,
      soakMetricsSnapshot.csvRow == expectedSoakRow else {
    fail("Soak metrics CSV output must remain stable and numeric-only")
}
for forbiddenField in ["source_text", "translated_text", "token", "endpoint", "model"] {
    guard !SoakMetricsSnapshot.csvHeader.contains(forbiddenField) else {
        fail("Soak metrics must not include sensitive or caption-content fields")
    }
}
print("PASS: privacy-safe soak metrics CSV")

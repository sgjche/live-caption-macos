import AppKit
import Combine
import Foundation
import LiveCaptionCore
import SwiftUI

@MainActor
final class AppModel: ObservableObject {
    @Published private(set) var permissionGranted = false
    @Published private(set) var captureRegion: CaptureRegion?
    @Published private(set) var isCapturing = false
    @Published private(set) var isStopping = false
    @Published private(set) var statusMessage = "Set up Screen Recording, a subtitle area, and an OCR language."
    @Published private(set) var stableText = ""
    @Published private(set) var lastError: String?
    @Published private(set) var supportedLanguages: [OCRLanguageOption] = []

    @Published private(set) var targetLanguages: [TranslationLanguageOption] = []
    @Published private(set) var selectedTargetLanguage = "en"
    @Published private(set) var providerPreset: ProviderPreset = .ollama
    @Published private(set) var providerEndpoint = ProviderPreset.ollama.defaultBaseURL.absoluteString
    @Published private(set) var selectedModelID = ""
    @Published private(set) var availableModels: [TranslationModel] = []
    @Published private(set) var providerConnectionState: ProviderConnectionState = .notTested
    @Published private(set) var translationItems: [CaptionTranslationItem] = []
    @Published private(set) var translationQueueCount = 0
    @Published private(set) var translationSkippedCount = 0
    @Published private(set) var translationBufferCapacity = TranslationBufferConfiguration.defaultCapacity
    @Published private(set) var translationSourceContextCount = TranslationSourceContextConfiguration.defaultPreviousCaptionCount
    @Published private(set) var translationLatencyMilliseconds: Double?
    @Published private(set) var translationError: String?
    @Published private(set) var isTranslating = false
    @Published private(set) var hasStoredProviderToken = false
    @Published private(set) var tokenStatusMessage = "No API token stored for this endpoint."
    @Published private(set) var isCaptionPanelVisible = false
    @Published private(set) var captionPanelMode: CaptionPanelMode = .watching
    @Published private(set) var currentCaption: CaptionHistoryEntry?
    @Published private(set) var captionHistoryEntries: [CaptionHistoryEntry] = []
    @Published private(set) var captionHistoryLimit = CaptionHistoryConfiguration.defaultHistoryLimit
    @Published private(set) var captionFontSize = CaptionAppearanceConfiguration.defaultFontSize
    @Published private(set) var captionBackgroundOpacity = CaptionAppearanceConfiguration.defaultBackgroundOpacity
    @Published private(set) var captionPadding = CaptionAppearanceConfiguration.defaultPadding

    @Published var selectedLanguage = "" {
        didSet {
            guard isInitialized, selectedLanguage != oldValue else { return }
            preferences.sourceLanguageIdentifier = selectedLanguage
            resetSourceContext(preservingCurrentCaption: false)
            resetTranslationForConfigurationChange(resubmitCurrentSubtitle: false)
        }
    }

    @Published var recognitionLevel: OCRRecognitionLevel = .accurate {
        didSet {
            reloadSupportedLanguages()
            guard isInitialized, recognitionLevel != oldValue else { return }
            preferences.recognitionLevelIdentifier = recognitionLevel.rawValue
            resetSourceContext(preservingCurrentCaption: false)
            resetTranslationForConfigurationChange(resubmitCurrentSubtitle: false)
        }
    }

    @Published var reducesBackgroundText = true {
        didSet {
            guard isInitialized else { return }
            preferences.reducesBackgroundText = reducesBackgroundText
        }
    }

    @Published var captureFramesPerSecond = SubtitleCaptureTuning.defaultFramesPerSecond {
        didSet {
            guard isInitialized else { return }
            preferences.framesPerSecond = captureFramesPerSecond
        }
    }

    @Published var confirmationFrames = SubtitleCaptureTuning.defaultConfirmationFrames {
        didSet {
            guard isInitialized else { return }
            preferences.confirmationFrames = confirmationFrames
        }
    }

    private let regionSelector = CaptureRegionSelector()
    private let captureAreaIndicator = CaptureAreaIndicator()
    private let captureService = ScreenCaptureService()
    private let preferences: PreferencesStore
    private let keychainStore: KeychainStore
    private let translationProvider: any TranslationProvider
    private let translationCoordinator = TranslationCoordinator()
    private let captionPanelController: CaptionPanelController
    let ocrDiagnostics = OCRDiagnosticsModel()

    private var captureSessionID: UUID?
    private var startTask: Task<Void, Never>?
    private var connectionTask: Task<Void, Never>?
    private var tokenRefreshTask: Task<Void, Never>?
    private var tokenRefreshID: UUID?
    private var tokenRefreshEndpoint: String?
    private var stopCompletionMessage = "Capture stopped."
    private var cancellables: Set<AnyCancellable> = []
    private var translationGeneration: UInt64 = 0
    private var translationContextGeneration: UInt64 = 0
    private var lastTranslationSourceText: String?
    private var sourceContextTracker = TranslationSourceContextTracker()
    private var currentSubtitlePreviousSourceTexts: [String] = []
    private var captionHistoryStore: CaptionHistoryStore
    private var soakMetricsRecorder: SoakMetricsRecorder?
    private var isInitialized = false

    init(
        preferences: PreferencesStore = PreferencesStore(),
        keychainStore: KeychainStore = KeychainStore(),
        translationProvider: any TranslationProvider = OpenAICompatibleProvider()
    ) {
        self.preferences = preferences
        self.keychainStore = keychainStore
        self.translationProvider = translationProvider
        captionPanelController = CaptionPanelController(
            savedFrame: preferences.captionPanelFrame
        )
        captionHistoryStore = CaptionHistoryStore(
            historyLimit: preferences.captionHistoryLimit
        )

        providerPreset = preferences.providerPreset
        providerEndpoint = preferences.endpoint(for: providerPreset)
        selectedModelID = preferences.selectedModel(for: providerPreset)
            ?? providerPreset.defaultModelID
            ?? ""
        selectedLanguage = preferences.sourceLanguageIdentifier
        selectedTargetLanguage = preferences.targetLanguageIdentifier
        recognitionLevel = OCRRecognitionLevel(
            rawValue: preferences.recognitionLevelIdentifier
        ) ?? .accurate
        reducesBackgroundText = preferences.reducesBackgroundText
        let tuning = SubtitleCaptureTuning(
            framesPerSecond: preferences.framesPerSecond,
            confirmationFrames: preferences.confirmationFrames
        )
        captureFramesPerSecond = tuning.framesPerSecond
        confirmationFrames = tuning.confirmationFrames
        translationBufferCapacity = preferences.translationBufferCapacity
        translationSourceContextCount = preferences.translationSourceContextCount
        captionHistoryLimit = preferences.captionHistoryLimit
        let captionAppearance = preferences.captionAppearanceConfiguration
        captionFontSize = captionAppearance.fontSize
        captionBackgroundOpacity = captionAppearance.backgroundOpacity
        captionPadding = captionAppearance.padding

        permissionGranted = ScreenPermissionService.isGranted
        reloadTargetLanguages()
        reloadSupportedLanguages()
        refreshTokenStatus()
        isInitialized = true
        preferences.sourceLanguageIdentifier = selectedLanguage
        preferences.targetLanguageIdentifier = selectedTargetLanguage
        preferences.recognitionLevelIdentifier = recognitionLevel.rawValue
        preferences.framesPerSecond = captureFramesPerSecond
        preferences.confirmationFrames = confirmationFrames
        preferences.translationBufferCapacity = translationBufferCapacity
        preferences.translationSourceContextCount = translationSourceContextCount
        preferences.captionHistoryLimit = captionHistoryLimit
        preferences.captionFontSize = captionFontSize
        preferences.captionBackgroundOpacity = captionBackgroundOpacity
        preferences.captionPadding = captionPadding

        captionPanelController.onFrameChanged = { [weak self] frame in
            self?.preferences.captionPanelFrame = frame
        }
        syncCaptionPanel()

        NotificationCenter.default
            .publisher(for: NSApplication.didChangeScreenParametersNotification)
            .sink { [weak self] _ in
                self?.screenParametersDidChange()
            }
            .store(in: &cancellables)

        soakMetricsRecorder = SoakMetricsRecorder.startIfConfigured { [weak self] in
            guard let self else { return .unavailable }
            return SoakApplicationMetrics(
                isCapturing: self.isCapturing,
                ocrLatencyMilliseconds: self.ocrDiagnostics.snapshot.latencyMilliseconds,
                translationLatencyMilliseconds: self.translationLatencyMilliseconds,
                queueDepth: self.translationQueueCount,
                skippedCaptions: self.translationSkippedCount
            )
        }
    }

    var canStart: Bool {
        permissionGranted
            && captureRegion != nil
            && !selectedLanguage.isEmpty
            && !isCapturing
    }

    var captureRegionDescription: String {
        guard let captureRegion else { return "No subtitle area selected" }
        let rect = captureRegion.sourceRect
        return "\(captureRegion.displayName) · x \(Int(rect.minX)), y \(Int(rect.minY)), \(Int(rect.width)) × \(Int(rect.height)) pt"
    }

    var subtitleCaptureTuning: SubtitleCaptureTuning {
        SubtitleCaptureTuning(
            framesPerSecond: captureFramesPerSecond,
            confirmationFrames: confirmationFrames
        )
    }

    var captionAppearanceConfiguration: CaptionAppearanceConfiguration {
        CaptionAppearanceConfiguration(
            fontSize: captionFontSize,
            backgroundOpacity: captionBackgroundOpacity,
            padding: captionPadding
        )
    }

    var confirmationDelayDescription: String {
        let milliseconds = subtitleCaptureTuning.estimatedConfirmationDelayMilliseconds
        return milliseconds == 0 ? "Immediate" : "About \(milliseconds) ms"
    }

    var languageConfiguration: LanguageConfiguration {
        LanguageConfiguration(
            sourceIdentifier: selectedLanguage,
            targetIdentifier: selectedTargetLanguage
        )
    }

    var providerStatusDescription: String {
        switch providerConnectionState {
        case .notTested:
            if providerPreset.requiresBearerToken, !hasStoredProviderToken {
                "API token required"
            } else {
                "Not connected"
            }
        case .testing:
            "Testing connection…"
        case .connected(let models):
            "Connected · \(models.count) model\(models.count == 1 ? "" : "s")"
        case .failed(let message):
            message
        }
    }

    var translationAvailabilityDescription: String {
        guard languageConfiguration.canTranslate else {
            return "OCR-only · choose different source and target languages"
        }
        guard !providerPreset.requiresBearerToken || hasStoredProviderToken else {
            return "OCR-only · add a Groq API token in Settings"
        }
        guard case .connected(let models) = providerConnectionState else {
            return "OCR-only · connect the translation provider"
        }
        guard !selectedModelID.isEmpty,
              models.contains(where: { $0.id == selectedModelID }) else {
            return "OCR-only · select a chat/instruct model"
        }
        return "Translation ready"
    }

    var translationIsReady: Bool {
        guard languageConfiguration.canTranslate,
              case .connected(let models) = providerConnectionState,
              !selectedModelID.isEmpty else {
            return false
        }
        return models.contains(where: { $0.id == selectedModelID })
    }

    var providerDataDisclosure: String? {
        guard providerPreset.isCloudHosted else { return nil }
        if translationSourceContextCount == 0 {
            return "Groq is cloud-hosted. The current confirmed source subtitle is sent to Groq; screenshots and diagnostic OCR stay on this Mac."
        }
        return "Groq is cloud-hosted. The current and up to \(translationSourceContextCount) earlier confirmed source subtitles are sent to Groq; screenshots, diagnostic OCR, and earlier translations stay on this Mac."
    }

    func updateTranslationBufferCapacity(_ capacity: Int) {
        guard !isCapturing else { return }
        let clampedCapacity = TranslationBufferConfiguration(capacity: capacity).capacity
        guard translationBufferCapacity != clampedCapacity else { return }
        translationBufferCapacity = clampedCapacity
        preferences.translationBufferCapacity = clampedCapacity
    }

    func updateTranslationSourceContextCount(_ count: Int) {
        guard !isCapturing else { return }
        let clampedCount = TranslationSourceContextConfiguration(
            previousCaptionCount: count
        ).previousCaptionCount
        guard translationSourceContextCount != clampedCount else { return }
        translationSourceContextCount = clampedCount
        preferences.translationSourceContextCount = clampedCount
    }

    func updateCaptionHistoryLimit(_ limit: Int) {
        let clampedLimit = CaptionHistoryConfiguration(historyLimit: limit).historyLimit
        guard captionHistoryLimit != clampedLimit else { return }
        captionHistoryLimit = clampedLimit
        preferences.captionHistoryLimit = clampedLimit
        captionHistoryStore.setHistoryLimit(clampedLimit)
        publishCaptionHistory()
    }

    func updateCaptionFontSize(_ fontSize: Double) {
        let value = CaptionAppearanceConfiguration(fontSize: fontSize).fontSize
        guard captionFontSize != value else { return }
        captionFontSize = value
        preferences.captionFontSize = value
        syncCaptionPanel()
    }

    func updateCaptionBackgroundOpacity(_ opacity: Double) {
        let value = CaptionAppearanceConfiguration(
            backgroundOpacity: opacity
        ).backgroundOpacity
        guard captionBackgroundOpacity != value else { return }
        captionBackgroundOpacity = value
        preferences.captionBackgroundOpacity = value
        syncCaptionPanel()
    }

    func updateCaptionPadding(_ padding: Double) {
        let value = CaptionAppearanceConfiguration(padding: padding).padding
        guard captionPadding != value else { return }
        captionPadding = value
        preferences.captionPadding = value
        syncCaptionPanel()
    }

    func showCaptionPanel() {
        isCaptionPanelVisible = true
        syncCaptionPanel()
        captionPanelController.show(mode: captionPanelMode)
    }

    func hideCaptionPanel() {
        captionPanelController.hide()
        isCaptionPanelVisible = false
    }

    func placeCaptionPanel() {
        captionPanelMode = .placement
        showCaptionPanel()
    }

    func watchCaptionPanel() {
        captionPanelMode = .watching
        showCaptionPanel()
    }

    func refreshPermissionStatus() {
        permissionGranted = ScreenPermissionService.isGranted
        if permissionGranted, captureRegion == nil {
            statusMessage = "Screen Recording is ready. Select the subtitle area."
        }
    }

    func requestPermission() {
        permissionGranted = ScreenPermissionService.request()
        statusMessage = permissionGranted
            ? "Screen Recording is ready. Select the subtitle area."
            : "Permission was requested. Enable Live Caption in Privacy & Security → Screen Recording, then reopen the app if macOS asks you to."
    }

    func selectRegion() {
        if isCapturing {
            stopCapture()
        }

        statusMessage = "Drag around the visible subtitle area."
        regionSelector.begin { [weak self] region in
            guard let self else { return }
            if let region {
                self.captureRegion = region
                self.statusMessage = "Subtitle area selected."
                self.lastError = nil
            } else {
                self.statusMessage = self.captureRegion == nil
                    ? "Subtitle area selection cancelled."
                    : "Keeping the previous subtitle area."
            }
        }
    }

    func selectTargetLanguage(_ identifier: String) {
        guard selectedTargetLanguage != identifier else { return }
        selectedTargetLanguage = identifier
        preferences.targetLanguageIdentifier = identifier
        resetSourceContext(preservingCurrentCaption: true)
        resetTranslationForConfigurationChange(resubmitCurrentSubtitle: true)
    }

    func selectProvider(_ preset: ProviderPreset) {
        guard providerPreset != preset else { return }
        providerPreset = preset
        preferences.providerPreset = preset
        providerEndpoint = preferences.endpoint(for: preset)
        selectedModelID = preferences.selectedModel(for: preset)
            ?? preset.defaultModelID
            ?? ""
        resetSourceContext(preservingCurrentCaption: true)
        invalidateProviderConnection()
        refreshTokenStatus()
    }

    func updateProviderEndpoint(_ endpoint: String) {
        guard providerEndpoint != endpoint else { return }
        providerEndpoint = endpoint
        preferences.setEndpoint(endpoint, for: providerPreset)
        selectedModelID = preferences.selectedModel(for: providerPreset)
            ?? providerPreset.defaultModelID
            ?? ""
        resetSourceContext(preservingCurrentCaption: true)
        invalidateProviderConnection()
        refreshTokenStatus()
    }

    func selectModel(_ modelID: String) {
        guard selectedModelID != modelID else { return }
        selectedModelID = modelID
        preferences.setSelectedModel(modelID.isEmpty ? nil : modelID, for: providerPreset)
        resetSourceContext(preservingCurrentCaption: true)
        resetTranslationForConfigurationChange(resubmitCurrentSubtitle: true)
    }

    func testProviderConnection() {
        connectionTask?.cancel()

        let endpoint: ProviderEndpoint
        do {
            endpoint = try ProviderEndpoint(rawValue: providerEndpoint)
        } catch {
            providerConnectionState = .failed(error.localizedDescription)
            availableModels = []
            return
        }

        let token: String?
        do {
            token = try keychainStore.loadToken(
                account: endpoint.keychainAccount
            )
        } catch {
            providerConnectionState = .failed(error.localizedDescription)
            availableModels = []
            return
        }
        let presetSnapshot = providerPreset
        guard !presetSnapshot.requiresBearerToken || token != nil else {
            providerConnectionState = .failed("Add a Groq API token in Settings before connecting.")
            availableModels = []
            return
        }

        let endpointSnapshot = endpoint.baseURL.absoluteString
        let configuration = ProviderConfiguration(
            preset: presetSnapshot,
            endpoint: endpoint,
            modelID: selectedModelID,
            bearerToken: token
        )
        providerConnectionState = .testing
        availableModels = []
        translationError = nil

        connectionTask = Task {
            do {
                let models = try await translationProvider.listModels(
                    configuration: configuration
                )
                try Task.checkCancellation()
                guard providerPreset == presetSnapshot,
                      (try? ProviderEndpoint(rawValue: providerEndpoint).baseURL.absoluteString) == endpointSnapshot else {
                    return
                }

                availableModels = models
                let modelBeforeConnection = selectedModelID
                if !models.contains(where: { $0.id == selectedModelID }) {
                    if let defaultModelID = presetSnapshot.defaultModelID,
                       models.contains(where: { $0.id == defaultModelID }) {
                        selectedModelID = defaultModelID
                        preferences.setSelectedModel(defaultModelID, for: presetSnapshot)
                    } else {
                        selectedModelID = ""
                        preferences.setSelectedModel(nil, for: presetSnapshot)
                    }
                } else if !selectedModelID.isEmpty {
                    preferences.setSelectedModel(selectedModelID, for: presetSnapshot)
                }
                if selectedModelID != modelBeforeConnection {
                    resetSourceContext(preservingCurrentCaption: true)
                }
                providerConnectionState = .connected(models)
                connectionTask = nil

                resetTranslationForConfigurationChange(resubmitCurrentSubtitle: true)
            } catch is CancellationError {
                return
            } catch let error as TranslationError where error == .cancelled {
                return
            } catch {
                guard !Task.isCancelled,
                      providerPreset == presetSnapshot,
                      (try? ProviderEndpoint(rawValue: providerEndpoint).baseURL.absoluteString) == endpointSnapshot else {
                    return
                }
                availableModels = []
                providerConnectionState = .failed(error.localizedDescription)
                connectionTask = nil
                resetTranslationForConfigurationChange(resubmitCurrentSubtitle: false)
            }
        }
    }

    func saveProviderToken(_ token: String) {
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            tokenStatusMessage = "Enter a token before saving, or use Clear Token."
            return
        }
        cancelTokenRefresh()
        do {
            let endpoint = try ProviderEndpoint(rawValue: providerEndpoint)
            try keychainStore.saveToken(
                trimmed,
                account: endpoint.keychainAccount
            )
            hasStoredProviderToken = true
            tokenStatusMessage = "API token stored securely for this endpoint."
            invalidateProviderConnection()
        } catch {
            tokenStatusMessage = error.localizedDescription
        }
    }

    func clearProviderToken() {
        cancelTokenRefresh()
        do {
            let endpoint = try ProviderEndpoint(rawValue: providerEndpoint)
            try keychainStore.deleteToken(
                account: endpoint.keychainAccount
            )
            hasStoredProviderToken = false
            tokenStatusMessage = providerPreset.requiresBearerToken
                ? "Groq requires an API token before connecting."
                : "No API token stored for this endpoint."
            invalidateProviderConnection()
        } catch {
            tokenStatusMessage = error.localizedDescription
        }
    }

    func refreshTokenStatus() {
        let endpoint: ProviderEndpoint
        do {
            endpoint = try ProviderEndpoint(rawValue: providerEndpoint)
        } catch {
            hasStoredProviderToken = false
            tokenStatusMessage = error.localizedDescription
            return
        }

        let account = endpoint.keychainAccount
        let endpointSnapshot = endpoint.baseURL.absoluteString
        let presetSnapshot = providerPreset
        let store = keychainStore
        if tokenRefreshTask != nil,
           tokenRefreshEndpoint == endpointSnapshot {
            return
        }
        cancelTokenRefresh()
        let refreshID = UUID()
        tokenRefreshID = refreshID
        tokenRefreshEndpoint = endpointSnapshot
        tokenStatusMessage = "Checking Keychain…"

        tokenRefreshTask = Task { [weak self] in
            let result = await Task.detached(priority: .utility) {
                do {
                    return TokenLookupResult.found(
                        try store.loadToken(account: account) != nil
                    )
                } catch {
                    return TokenLookupResult.failed(error.localizedDescription)
                }
            }.value

            guard let self,
                  !Task.isCancelled,
                  self.tokenRefreshID == refreshID,
                  self.providerPreset == presetSnapshot,
                  (try? ProviderEndpoint(
                    rawValue: self.providerEndpoint
                  ).baseURL.absoluteString) == endpointSnapshot else {
                return
            }

            switch result {
            case .found(let hasToken):
                self.hasStoredProviderToken = hasToken
                if hasToken {
                    self.tokenStatusMessage = "API token stored securely for this endpoint."
                } else if presetSnapshot.requiresBearerToken {
                    self.tokenStatusMessage = "Groq requires an API token before connecting."
                } else {
                    self.tokenStatusMessage = "No API token stored for this endpoint."
                }
            case .failed(let message):
                self.hasStoredProviderToken = false
                self.tokenStatusMessage = message
            }
            self.tokenRefreshTask = nil
            self.tokenRefreshID = nil
            self.tokenRefreshEndpoint = nil
        }
    }

    private func cancelTokenRefresh() {
        tokenRefreshTask?.cancel()
        tokenRefreshTask = nil
        tokenRefreshID = nil
        tokenRefreshEndpoint = nil
    }

    func startCapture() {
        refreshPermissionStatus()
        guard permissionGranted else {
            requestPermission()
            return
        }
        guard let captureRegion else {
            statusMessage = "Select the subtitle area before starting."
            return
        }
        guard !selectedLanguage.isEmpty else {
            statusMessage = "Select a supported OCR language before starting."
            return
        }

        lastError = nil
        stableText = ""
        ocrDiagnostics.reset()
        translationItems = []
        translationQueueCount = 0
        translationSkippedCount = 0
        translationLatencyMilliseconds = nil
        translationError = nil
        isTranslating = false
        lastTranslationSourceText = nil
        sourceContextTracker.reset()
        currentSubtitlePreviousSourceTexts = []
        captionHistoryStore.reset()
        publishCaptionHistory()
        captionPanelMode = .watching
        showCaptionPanel()
        translationGeneration &+= 1
        statusMessage = "Starting capture…"
        let sessionID = UUID()
        captureSessionID = sessionID
        isCapturing = true
        isStopping = false

        startTask = Task {
            guard let sessionTranslationGeneration = await startTranslationSession(
                sessionID: sessionID
            ) else { return }
            do {
                try await captureService.start(
                    sessionID: sessionID,
                    region: captureRegion,
                    languageIdentifier: selectedLanguage,
                    recognitionLevel: recognitionLevel,
                    reducesBackgroundText: reducesBackgroundText,
                    tuning: subtitleCaptureTuning,
                    onFrame: { [weak self] result in
                        guard self?.captureSessionID == sessionID else { return }
                        self?.receive(result)
                    },
                    onError: { [weak self] error in
                        guard self?.captureSessionID == sessionID else { return }
                        self?.receive(error)
                    },
                    onStopped: { [weak self] error in
                        self?.receiveStopped(sessionID: sessionID, error: error)
                    }
                )
                try Task.checkCancellation()
                guard captureSessionID == sessionID else {
                    await captureService.stop(sessionID: sessionID)
                    await translationCoordinator.stopSession(
                        sessionID,
                        commandGeneration: sessionTranslationGeneration
                    )
                    return
                }
                guard !isStopping else { return }
                startTask = nil
                captureAreaIndicator.show(region: captureRegion)
                statusMessage = "Capturing and recognizing subtitles locally."
            } catch {
                guard captureSessionID == sessionID else { return }
                translationGeneration &+= 1
                let stopGeneration = translationGeneration
                await translationCoordinator.stopSession(
                    sessionID,
                    commandGeneration: stopGeneration
                )
                startTask = nil
                if isStopping { return }
                if error is CancellationError {
                    captureAreaIndicator.hide()
                    captureSessionID = nil
                    isCapturing = false
                    statusMessage = "Capture stopped."
                    return
                }
                captureAreaIndicator.hide()
                captureSessionID = nil
                isCapturing = false
                receive(error)
            }
        }
    }

    private func startTranslationSession(sessionID: UUID) async -> UInt64? {
        while captureSessionID == sessionID,
              !isStopping,
              !Task.isCancelled {
            translationGeneration &+= 1
            let commandGeneration = translationGeneration
            translationContextGeneration = commandGeneration
            if await translationCoordinator.startSession(
                sessionID,
                commandGeneration: commandGeneration,
                bufferConfiguration: TranslationBufferConfiguration(
                    capacity: translationBufferCapacity
                ),
                onSnapshot: { [weak self] snapshot in
                    await self?.receiveTranslationSnapshot(snapshot)
                }
            ) {
                return commandGeneration
            }
        }
        return nil
    }

    func stopCapture() {
        stopCapture(completionMessage: "Capture stopped.")
    }

    func screenParametersDidChange() {
        guard captureRegion != nil else { return }
        captureRegion = nil
        captureAreaIndicator.hide()

        let message = "Display configuration changed. Select the subtitle area again."
        if isCapturing {
            stopCapture(completionMessage: message)
        } else {
            statusMessage = message
        }
    }

    private func stopCapture(completionMessage: String) {
        stopCompletionMessage = completionMessage
        guard isCapturing,
              !isStopping,
              let sessionID = captureSessionID else { return }
        startTask?.cancel()
        captureAreaIndicator.hide()
        isStopping = true
        lastTranslationSourceText = nil
        translationGeneration &+= 1
        let stopGeneration = translationGeneration
        statusMessage = "Stopping capture…"

        Task {
            await translationCoordinator.stopSession(
                sessionID,
                commandGeneration: stopGeneration
            )
            await captureService.stop(sessionID: sessionID)
            guard captureSessionID == sessionID else { return }
            captureAreaIndicator.hide()
            startTask = nil
            captureSessionID = nil
            isCapturing = false
            isStopping = false
            statusMessage = stopCompletionMessage
        }
    }

    private func reloadSupportedLanguages() {
        let identifiers = OCRLanguageCatalog.supportedIdentifiers(
            for: recognitionLevel.visionLevel
        )
        supportedLanguages = identifiers
            .map(OCRLanguageOption.init(identifier:))
            .sorted { $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending }

        if identifiers.contains(selectedLanguage) { return }
        selectedLanguage = identifiers.first(where: { $0.hasPrefix("ja") })
            ?? identifiers.first(where: { $0.hasPrefix("en") })
            ?? identifiers.first
            ?? ""
    }

    private func reloadTargetLanguages() {
        targetLanguages = TargetLanguageCatalog.identifiers
            .map(TranslationLanguageOption.init(identifier:))
            .sorted { $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending }
        if !TargetLanguageCatalog.identifiers.contains(selectedTargetLanguage) {
            selectedTargetLanguage = "en"
        }
    }

    private func receive(_ result: OCRFrameResult) {
        ocrDiagnostics.submit(result)
        if let stableText = result.stableText {
            self.stableText = stableText
            let now = DispatchTime.now().uptimeNanoseconds
            if stableText.isEmpty {
                sourceContextTracker.markStableBlank(at: now)
                currentSubtitlePreviousSourceTexts = []
                clearTranslationForBlankSubtitle()
            } else {
                currentSubtitlePreviousSourceTexts = sourceContextTracker.observeConfirmedCaption(
                    stableText,
                    at: now,
                    configuration: TranslationSourceContextConfiguration(
                        previousCaptionCount: translationSourceContextCount
                    )
                )
                submitTranslationIfReady(sourceText: stableText)
            }
        }
    }

    private func submitTranslationIfReady(sourceText: String) {
        guard let sessionID = captureSessionID,
              translationIsReady,
              sourceText != lastTranslationSourceText else {
            return
        }

        let configuration: ProviderConfiguration
        do {
            configuration = try currentProviderConfiguration()
        } catch {
            translationError = error.localizedDescription
            return
        }

        let sourceLanguageName = Locale.current.localizedString(
            forIdentifier: selectedLanguage
        ) ?? selectedLanguage
        let targetLanguageName = Locale.current.localizedString(
            forIdentifier: selectedTargetLanguage
        ) ?? selectedTargetLanguage
        let request = TranslationRequest(
            sourceText: sourceText,
            previousSourceTexts: currentSubtitlePreviousSourceTexts,
            languageConfiguration: languageConfiguration,
            sourceLanguageName: sourceLanguageName,
            targetLanguageName: targetLanguageName
        )

        translationGeneration &+= 1
        let generation = translationGeneration
        let resetDuplicateGate = lastTranslationSourceText == nil
        lastTranslationSourceText = sourceText
        isTranslating = true
        translationError = nil

        Task {
            let submitted = await translationCoordinator.submit(
                request,
                configuration: configuration,
                provider: translationProvider,
                commandGeneration: generation,
                resetDuplicateGate: resetDuplicateGate
            )
            if !submitted,
               captureSessionID == sessionID,
               translationGeneration == generation {
                isTranslating = translationQueueCount > 0
            }
        }
    }

    private func receiveTranslationSnapshot(_ snapshot: TranslationQueueSnapshot) {
        guard snapshot.contextGeneration == translationContextGeneration else { return }
        if let snapshotSessionID = snapshot.sessionID,
           let captureSessionID,
           snapshotSessionID != captureSessionID {
            return
        }

        translationItems = snapshot.items
        translationQueueCount = snapshot.queuedCount
        translationSkippedCount = snapshot.skippedCount
        isTranslating = snapshot.isBusy
        translationLatencyMilliseconds = snapshot.items.reversed()
            .compactMap(\.latencyMilliseconds)
            .first
        translationError = snapshot.items.reversed().compactMap { item in
            guard case .failed(let error) = item.state else { return nil }
            return error.localizedDescription
        }.first
        captionHistoryStore.observe(snapshot.items)
        publishCaptionHistory()
    }

    private func clearTranslationForBlankSubtitle() {
        translationGeneration &+= 1
        lastTranslationSourceText = nil
        let clearGeneration = translationGeneration
        Task {
            await translationCoordinator.markStableBlank(
                commandGeneration: clearGeneration
            )
        }
    }

    private func resetTranslationForConfigurationChange(
        resubmitCurrentSubtitle: Bool
    ) {
        translationGeneration &+= 1
        lastTranslationSourceText = nil
        translationItems = []
        translationQueueCount = 0
        translationSkippedCount = 0
        translationLatencyMilliseconds = nil
        translationError = nil
        isTranslating = false
        captionHistoryStore.reset()
        publishCaptionHistory()
        let resetGeneration = translationGeneration
        translationContextGeneration = resetGeneration

        Task {
            let accepted = await translationCoordinator.resetForProviderChange(
                commandGeneration: resetGeneration
            )
            if accepted,
               resubmitCurrentSubtitle,
               isCapturing,
               !isStopping,
               !stableText.isEmpty {
                submitTranslationIfReady(sourceText: stableText)
            }
        }
    }

    private func resetSourceContext(preservingCurrentCaption: Bool) {
        sourceContextTracker.reset()
        currentSubtitlePreviousSourceTexts = []
        if preservingCurrentCaption, !stableText.isEmpty {
            sourceContextTracker.seedCurrentCaption(stableText)
        }
    }

    private func invalidateProviderConnection() {
        connectionTask?.cancel()
        connectionTask = nil
        providerConnectionState = .notTested
        availableModels = []
        resetTranslationForConfigurationChange(resubmitCurrentSubtitle: false)
    }

    private func currentProviderConfiguration() throws -> ProviderConfiguration {
        let endpoint = try ProviderEndpoint(rawValue: providerEndpoint)
        let token = try keychainStore.loadToken(
            account: endpoint.keychainAccount
        )
        return ProviderConfiguration(
            preset: providerPreset,
            endpoint: endpoint,
            modelID: selectedModelID,
            bearerToken: token
        )
    }

    private func receive(_ error: Error) {
        lastError = error.localizedDescription
        statusMessage = "Capture or OCR reported an error."
    }

    private func receiveStopped(sessionID: UUID, error: Error) {
        guard captureSessionID == sessionID else { return }
        startTask?.cancel()
        captureAreaIndicator.hide()
        startTask = nil
        captureSessionID = nil
        isCapturing = false
        isStopping = false
        isTranslating = false
        lastTranslationSourceText = nil
        translationGeneration &+= 1
        let stopGeneration = translationGeneration
        Task {
            await translationCoordinator.stopSession(
                sessionID,
                commandGeneration: stopGeneration
            )
        }
        lastError = error.localizedDescription
        statusMessage = "Capture stopped unexpectedly."
    }

    private func publishCaptionHistory() {
        currentCaption = captionHistoryStore.current
        captionHistoryEntries = captionHistoryStore.history
        syncCaptionPanel()
    }

    private func syncCaptionPanel() {
        captionPanelController.update(
            current: currentCaption,
            history: captionHistoryEntries,
            appearance: captionAppearanceConfiguration,
            mode: captionPanelMode,
            sourceLayoutDirection: layoutDirection(for: selectedLanguage),
            targetLayoutDirection: layoutDirection(for: selectedTargetLanguage)
        )
    }

    private func layoutDirection(for languageIdentifier: String) -> LayoutDirection {
        Locale.Language(identifier: languageIdentifier).characterDirection == .rightToLeft
            ? .rightToLeft
            : .leftToRight
    }
}

struct OCRLanguageOption: Identifiable, Hashable {
    let identifier: String
    let displayName: String

    var id: String { identifier }

    init(identifier: String) {
        self.identifier = identifier
        displayName = Locale.current.localizedString(forIdentifier: identifier)
            ?? identifier
    }
}

struct TranslationLanguageOption: Identifiable, Hashable {
    let identifier: String
    let displayName: String

    var id: String { identifier }

    init(identifier: String) {
        self.identifier = identifier
        displayName = Locale.current.localizedString(forIdentifier: identifier)
            ?? identifier
    }
}

private enum TokenLookupResult: Sendable {
    case found(Bool)
    case failed(String)
}

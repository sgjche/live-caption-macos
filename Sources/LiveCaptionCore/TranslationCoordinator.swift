import Foundation

public actor TranslationCoordinator {
    public typealias SnapshotHandler = @Sendable (TranslationQueueSnapshot) async -> Void

    private struct Work: Sendable {
        let itemID: UUID
        let sessionID: UUID
        let epoch: UInt64
        let request: TranslationRequest
        let configuration: ProviderConfiguration
        let provider: any TranslationProvider
    }

    private var activeSessionID: UUID?
    private var sequence: UInt64 = 0
    private var epoch: UInt64 = 0
    private var activeTask: Task<Void, Never>?
    private var activeWork: Work?
    private var pendingWork: [Work] = []
    private var items: [CaptionTranslationItem] = []
    private var lastSubmittedText: String?
    private var highestCommandGeneration: UInt64?
    private var contextGeneration: UInt64 = 0
    private var bufferConfiguration = TranslationBufferConfiguration()
    private var skippedCount = 0
    private var onSnapshot: SnapshotHandler?

    public init() {}

    @discardableResult
    public func startSession(
        _ sessionID: UUID,
        commandGeneration: UInt64,
        bufferConfiguration: TranslationBufferConfiguration = .init(),
        onSnapshot: @escaping SnapshotHandler = { _ in }
    ) async -> Bool {
        guard accept(commandGeneration) else { return false }
        invalidateUnfinishedWork(clearTimeline: true, clearLastSubmittedText: true)
        activeSessionID = sessionID
        contextGeneration = commandGeneration
        self.bufferConfiguration = bufferConfiguration
        self.onSnapshot = onSnapshot
        skippedCount = 0
        await publishSnapshot()
        return true
    }

    @discardableResult
    public func stopSession(
        _ sessionID: UUID,
        commandGeneration: UInt64
    ) async -> Bool {
        guard activeSessionID == sessionID else { return false }
        if let highestCommandGeneration {
            self.highestCommandGeneration = max(highestCommandGeneration, commandGeneration)
        } else {
            highestCommandGeneration = commandGeneration
        }

        invalidateUnfinishedWork(clearTimeline: false, clearLastSubmittedText: true)
        items.removeAll { item in
            item.state == .pending || item.state == .translating
        }
        activeSessionID = nil
        await publishSnapshot()
        return true
    }

    @discardableResult
    public func markStableBlank(commandGeneration: UInt64) -> Bool {
        guard accept(commandGeneration) else { return false }
        lastSubmittedText = nil
        return true
    }

    @discardableResult
    public func resetForProviderChange(commandGeneration: UInt64) async -> Bool {
        guard accept(commandGeneration) else { return false }
        invalidateUnfinishedWork(clearTimeline: true, clearLastSubmittedText: true)
        contextGeneration = commandGeneration
        skippedCount = 0
        await publishSnapshot()
        return true
    }

    @discardableResult
    public func submit(
        _ request: TranslationRequest,
        configuration: ProviderConfiguration,
        provider: any TranslationProvider,
        commandGeneration: UInt64,
        resetDuplicateGate: Bool = false
    ) async -> Bool {
        let sourceText = request.sourceText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard accept(commandGeneration),
              let sessionID = activeSessionID,
              !sourceText.isEmpty else {
            return false
        }
        if resetDuplicateGate {
            lastSubmittedText = nil
        }
        guard sourceText != lastSubmittedText else { return false }

        sequence &+= 1
        lastSubmittedText = sourceText
        makeRoomForNewestItem()

        let item = CaptionTranslationItem(
            sessionID: sessionID,
            sequence: sequence,
            sourceText: sourceText,
            state: .pending
        )
        let work = Work(
            itemID: item.id,
            sessionID: sessionID,
            epoch: epoch,
            request: request,
            configuration: configuration,
            provider: provider
        )
        items.append(item)
        pendingWork.append(work)
        await publishSnapshot()
        await startNextIfNeeded()
        return true
    }

    private func makeRoomForNewestItem() {
        guard items.count >= bufferConfiguration.capacity else { return }

        if let oldestPending = pendingWork.first {
            pendingWork.removeFirst()
            items.removeAll { $0.id == oldestPending.itemID }
            skippedCount += 1
            return
        }

        if let oldestFinishedIndex = items.firstIndex(where: { item in
            item.id != activeWork?.itemID
                && item.state != .pending
                && item.state != .translating
        }) {
            items.remove(at: oldestFinishedIndex)
        }
    }

    private func startNextIfNeeded() async {
        guard activeWork == nil,
              activeSessionID != nil,
              !pendingWork.isEmpty else {
            return
        }

        let work = pendingWork.removeFirst()
        activeWork = work
        updateItem(work.itemID) { item in
            CaptionTranslationItem(
                id: item.id,
                sessionID: item.sessionID,
                sequence: item.sequence,
                sourceText: item.sourceText,
                state: .translating
            )
        }
        await publishSnapshot()

        activeTask = Task { [weak self] in
            do {
                let result = try await work.provider.translate(
                    work.request,
                    configuration: work.configuration
                )
                await self?.finish(work: work, result: .success(result))
            } catch {
                await self?.finish(
                    work: work,
                    result: .failure(Self.translationError(from: error))
                )
            }
        }
    }

    private func finish(
        work: Work,
        result: Result<TranslationResult, TranslationError>
    ) async {
        guard activeSessionID == work.sessionID,
              epoch == work.epoch,
              activeWork?.itemID == work.itemID else {
            return
        }

        switch result {
        case .success(let translation):
            updateItem(work.itemID) { item in
                CaptionTranslationItem(
                    id: item.id,
                    sessionID: item.sessionID,
                    sequence: item.sequence,
                    sourceText: item.sourceText,
                    translatedText: translation.translatedText,
                    latencyMilliseconds: translation.latencyMilliseconds,
                    state: .translated
                )
            }
        case .failure(let error):
            updateItem(work.itemID) { item in
                CaptionTranslationItem(
                    id: item.id,
                    sessionID: item.sessionID,
                    sequence: item.sequence,
                    sourceText: item.sourceText,
                    state: .failed(error)
                )
            }
        }

        activeWork = nil
        activeTask = nil
        await publishSnapshot()
        await startNextIfNeeded()
    }

    private func updateItem(
        _ id: UUID,
        transform: (CaptionTranslationItem) -> CaptionTranslationItem
    ) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index] = transform(items[index])
    }

    private func invalidateUnfinishedWork(
        clearTimeline: Bool,
        clearLastSubmittedText: Bool
    ) {
        epoch &+= 1
        activeTask?.cancel()
        activeTask = nil
        activeWork = nil
        pendingWork.removeAll()
        if clearTimeline {
            items.removeAll()
        }
        if clearLastSubmittedText {
            lastSubmittedText = nil
        }
    }

    private func accept(_ commandGeneration: UInt64) -> Bool {
        if let highestCommandGeneration,
           commandGeneration < highestCommandGeneration {
            return false
        }
        highestCommandGeneration = commandGeneration
        return true
    }

    private func publishSnapshot() async {
        guard let onSnapshot else { return }
        let timelineSessionID = activeSessionID ?? items.first?.sessionID
        await onSnapshot(
            TranslationQueueSnapshot(
                sessionID: timelineSessionID,
                contextGeneration: contextGeneration,
                items: items,
                queuedCount: items.filter { item in
                    item.state == .pending || item.state == .translating
                }.count,
                capacity: bufferConfiguration.capacity,
                skippedCount: skippedCount
            )
        )
    }

    private static func translationError(from error: Error) -> TranslationError {
        if let translationError = error as? TranslationError {
            return translationError
        }
        if error is CancellationError {
            return .cancelled
        }
        return .connectionUnavailable
    }
}

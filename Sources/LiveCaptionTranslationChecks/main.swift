import Darwin
import Foundation
import LiveCaptionCore

private func fail(_ message: String) -> Never {
    print("FAIL: \(message)")
    exit(1)
}

private func requestBodyData(_ request: URLRequest) -> Data? {
    if let body = request.httpBody { return body }
    guard let stream = request.httpBodyStream else { return nil }

    stream.open()
    defer { stream.close() }
    var data = Data()
    var buffer = [UInt8](repeating: 0, count: 4_096)
    while stream.hasBytesAvailable {
        let count = stream.read(&buffer, maxLength: buffer.count)
        if count < 0 { return nil }
        if count == 0 { break }
        data.append(buffer, count: count)
    }
    return data
}

private final class StubURLProtocol: URLProtocol {
    static var handler: ((URLRequest) throws -> (HTTPURLResponse, Data))?

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let handler = Self.handler else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }

        do {
            let (response, data) = try handler(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}

private actor SnapshotRecorder {
    private struct Waiter {
        let sourceText: String?
        let state: CaptionTranslationState?
        let skippedCount: Int?
        let continuation: CheckedContinuation<Void, Never>
    }

    private var latestSnapshot: TranslationQueueSnapshot?
    private var waiters: [Waiter] = []

    func append(_ snapshot: TranslationQueueSnapshot) {
        latestSnapshot = snapshot
        let ready = waiters.filter { matches($0, snapshot: snapshot) }
        waiters.removeAll { matches($0, snapshot: snapshot) }
        ready.forEach { $0.continuation.resume() }
    }

    func latest() -> TranslationQueueSnapshot? {
        latestSnapshot
    }

    func waitFor(
        sourceText: String? = nil,
        state: CaptionTranslationState? = nil,
        skippedCount: Int? = nil
    ) async {
        if let latestSnapshot,
           matches(
               sourceText: sourceText,
               state: state,
               skippedCount: skippedCount,
               snapshot: latestSnapshot
           ) {
            return
        }
        await withCheckedContinuation { continuation in
            waiters.append(
                Waiter(
                    sourceText: sourceText,
                    state: state,
                    skippedCount: skippedCount,
                    continuation: continuation
                )
            )
        }
    }

    private func matches(_ waiter: Waiter, snapshot: TranslationQueueSnapshot) -> Bool {
        matches(
            sourceText: waiter.sourceText,
            state: waiter.state,
            skippedCount: waiter.skippedCount,
            snapshot: snapshot
        )
    }

    private func matches(
        sourceText: String?,
        state: CaptionTranslationState?,
        skippedCount: Int?,
        snapshot: TranslationQueueSnapshot
    ) -> Bool {
        if let skippedCount,
           snapshot.skippedCount != skippedCount {
            return false
        }
        guard let sourceText else { return true }
        return snapshot.items.contains { item in
            item.sourceText == sourceText
                && (state == nil || item.state == state)
        }
    }
}

private actor ControlledProvider: TranslationProvider {
    private enum Outcome {
        case success(TranslationResult)
        case failure(TranslationError)
    }

    private var submittedTexts: [String] = []
    private var submissionCounts: [String: Int] = [:]
    private var pending: [String: [CheckedContinuation<Outcome, Never>]] = [:]
    private var submissionWaiters: [String: [(count: Int, continuation: CheckedContinuation<Void, Never>)]] = [:]
    private var completionCounts: [String: Int] = [:]
    private var completionWaiters: [String: [(count: Int, continuation: CheckedContinuation<Void, Never>)]] = [:]

    func listModels(configuration: ProviderConfiguration) async throws -> [TranslationModel] {
        [TranslationModel(id: configuration.modelID)]
    }

    func translate(
        _ request: TranslationRequest,
        configuration: ProviderConfiguration
    ) async throws -> TranslationResult {
        submittedTexts.append(request.sourceText)
        submissionCounts[request.sourceText, default: 0] += 1
        resumeWaiters(
            in: &submissionWaiters,
            text: request.sourceText,
            count: submissionCounts[request.sourceText, default: 0]
        )

        let outcome = await withCheckedContinuation { continuation in
            pending[request.sourceText, default: []].append(continuation)
        }
        completionCounts[request.sourceText, default: 0] += 1
        resumeWaiters(
            in: &completionWaiters,
            text: request.sourceText,
            count: completionCounts[request.sourceText, default: 0]
        )

        switch outcome {
        case .success(let result):
            return result
        case .failure(let error):
            throw error
        }
    }

    func requests() -> [String] {
        submittedTexts
    }

    func waitForSubmission(_ text: String, count: Int = 1) async {
        guard submissionCounts[text, default: 0] < count else { return }
        await withCheckedContinuation { continuation in
            submissionWaiters[text, default: []].append((count, continuation))
        }
    }

    func waitForCompletion(_ text: String, count: Int = 1) async {
        guard completionCounts[text, default: 0] < count else { return }
        await withCheckedContinuation { continuation in
            completionWaiters[text, default: []].append((count, continuation))
        }
    }

    func succeed(_ text: String) -> Bool {
        guard var continuations = pending[text], !continuations.isEmpty else { return false }
        let continuation = continuations.removeFirst()
        pending[text] = continuations
        continuation.resume(
            returning: .success(
                TranslationResult(
                    sourceText: text,
                    translatedText: "translated: \(text)",
                    latencyMilliseconds: 10
                )
            )
        )
        return true
    }

    func fail(_ text: String, with error: TranslationError) -> Bool {
        guard var continuations = pending[text], !continuations.isEmpty else { return false }
        let continuation = continuations.removeFirst()
        pending[text] = continuations
        continuation.resume(returning: .failure(error))
        return true
    }

    private func resumeWaiters(
        in waiters: inout [String: [(count: Int, continuation: CheckedContinuation<Void, Never>)]],
        text: String,
        count: Int
    ) {
        let ready = waiters[text, default: []].filter { count >= $0.count }
        waiters[text] = waiters[text, default: []].filter { count < $0.count }
        ready.forEach { $0.continuation.resume() }
    }
}

@main
private enum TranslationChecks {
    static func main() async {
        let sessionConfiguration = URLSessionConfiguration.ephemeral
        sessionConfiguration.protocolClasses = [StubURLProtocol.self]
        let provider = OpenAICompatibleProvider(
            session: URLSession(configuration: sessionConfiguration)
        )
        guard let endpoint = try? ProviderEndpoint(
            rawValue: "http://127.0.0.1:11434/v1"
        ) else {
            fail("Expected the Ollama endpoint fixture to be valid")
        }
        let configuration = ProviderConfiguration(
            preset: .ollama,
            endpoint: endpoint,
            modelID: "translator-model",
            bearerToken: "secret-token"
        )

        StubURLProtocol.handler = { request in
            guard request.url == endpoint.modelsURL else {
                fail("Model listing used the wrong URL: \(request.url?.absoluteString ?? "nil")")
            }
            guard request.httpMethod == "GET" else {
                fail("Model listing must use GET")
            }
            guard request.timeoutInterval == 3 else {
                fail("Model listing must use the approved 3-second timeout")
            }
            guard request.value(forHTTPHeaderField: "Authorization") == "Bearer secret-token" else {
                fail("Model listing must include the configured bearer token")
            }
            let response = HTTPURLResponse(
                url: endpoint.modelsURL,
                statusCode: 200,
                httpVersion: nil,
                headerFields: ["Content-Type": "application/json"]
            )!
            let data = Data(#"{"data":[{"id":"z-model"},{"id":"a-model"}]}"#.utf8)
            return (response, data)
        }

        do {
            let models = try await provider.listModels(configuration: configuration)
            guard models.map(\.id) == ["a-model", "z-model"] else {
                fail("Models must be decoded and sorted by identifier")
            }
        } catch {
            fail("Model listing failed: \(error.localizedDescription)")
        }

        print("PASS: OpenAI-compatible model listing")

        let expectedContextUserMessage = """
        [EARLIER SOURCE SUBTITLE 1 — CONTEXT ONLY]
        「ここは危険だ」

        [EARLIER SOURCE SUBTITLE 2 — CONTEXT ONLY]
        「急ごう」

        [CURRENT SOURCE SUBTITLE — TRANSLATE ONLY]
        「行こう」
        """

        StubURLProtocol.handler = { request in
            guard request.url == endpoint.chatCompletionsURL else {
                fail("Translation used the wrong URL: \(request.url?.absoluteString ?? "nil")")
            }
            guard let body = requestBodyData(request) else {
                fail("Translation request had no JSON body")
            }
            guard request.httpMethod == "POST",
                  request.value(forHTTPHeaderField: "Content-Type") == "application/json",
                  request.timeoutInterval == 12,
                  let json = try JSONSerialization.jsonObject(with: body) as? [String: Any],
                  json["model"] as? String == "translator-model",
                  json["stream"] as? Bool == false,
                  json["temperature"] as? Double == 0.1,
                  json["max_tokens"] as? Int == 128,
                  json["reasoning_effort"] as? String == "none",
                  let messages = json["messages"] as? [[String: String]],
                  messages.count == 2 else {
                fail("Translation request did not match the approved payload or 12-second timeout: \(String(decoding: body, as: UTF8.self))")
            }

            let expectedInstruction = "This is a translation-only task. Translate the current live subtitle from Japanese (ja-JP) to English (en). Earlier source subtitles may be provided only to clarify the current subtitle. Translate only the text labeled CURRENT SOURCE SUBTITLE; never translate, repeat, or answer the earlier context. Return only the translated current subtitle. Preserve natural line breaks. Omit isolated OCR fragments or words unrelated to the subtitle. Do not reason, explain, annotate, or quote the source."
            guard messages[0] == ["role": "system", "content": expectedInstruction],
                  messages[1] == ["role": "user", "content": expectedContextUserMessage],
                  messages[1]["content"]?.contains("This place is dangerous") == false else {
                fail("Translation request used the wrong prompt or source subtitle")
            }

            let response = HTTPURLResponse(
                url: endpoint.chatCompletionsURL,
                statusCode: 200,
                httpVersion: nil,
                headerFields: ["Content-Type": "application/json"]
            )!
            let data = Data(#"{"choices":[{"message":{"content":"  Let's go.  "}}]}"#.utf8)
            return (response, data)
        }

        let translationRequest = TranslationRequest(
            sourceText: "「行こう」",
            previousSourceTexts: ["「ここは危険だ」", "「急ごう」"],
            languageConfiguration: LanguageConfiguration(
                sourceIdentifier: "ja-JP",
                targetIdentifier: "en"
            ),
            sourceLanguageName: "Japanese",
            targetLanguageName: "English"
        )

        do {
            let result = try await provider.translate(
                translationRequest,
                configuration: configuration
            )
            guard result.sourceText == "「行こう」",
                  result.translatedText == "Let's go.",
                  result.latencyMilliseconds >= 0 else {
                fail("Translation result must contain trimmed caption text and latency")
            }
        } catch {
            fail("Translation failed: \(error.localizedDescription)")
        }

        print("PASS: OpenAI-compatible subtitle translation")

        let bearerlessConfiguration = ProviderConfiguration(
            preset: .lmStudio,
            endpoint: endpoint,
            modelID: "translator-model"
        )
        StubURLProtocol.handler = { request in
            guard request.value(forHTTPHeaderField: "Authorization") == nil else {
                fail("Requests without a stored token must omit Authorization")
            }
            return (
                HTTPURLResponse(
                    url: request.url!,
                    statusCode: 200,
                    httpVersion: nil,
                    headerFields: nil
                )!,
                Data(#"{"data":[{"id":"translator-model"}]}"#.utf8)
            )
        }
        do {
            _ = try await provider.listModels(configuration: bearerlessConfiguration)
        } catch {
            fail("Bearerless local provider request failed: \(error.localizedDescription)")
        }

        StubURLProtocol.handler = { request in
            guard request.value(forHTTPHeaderField: "Authorization") == nil,
                  let body = requestBodyData(request),
                  let json = try JSONSerialization.jsonObject(with: body) as? [String: Any],
                  json["reasoning_effort"] == nil else {
                fail("LM Studio translation requests must omit Ollama-only reasoning_effort")
            }
            return (
                HTTPURLResponse(
                    url: request.url!,
                    statusCode: 200,
                    httpVersion: nil,
                    headerFields: nil
                )!,
                Data(#"{"choices":[{"message":{"content":"Let's go."}}]}"#.utf8)
            )
        }
        do {
            _ = try await provider.translate(
                translationRequest,
                configuration: bearerlessConfiguration
            )
        } catch {
            fail("Bearerless LM Studio translation failed: \(error.localizedDescription)")
        }

        let customConfiguration = ProviderConfiguration(
            preset: .custom,
            endpoint: endpoint,
            modelID: "translator-model"
        )
        StubURLProtocol.handler = { request in
            guard let body = requestBodyData(request),
                  let json = try JSONSerialization.jsonObject(with: body) as? [String: Any],
                  json["reasoning_effort"] == nil else {
                fail("Custom translation requests must omit Ollama-only reasoning_effort")
            }
            return (
                HTTPURLResponse(
                    url: request.url!,
                    statusCode: 200,
                    httpVersion: nil,
                    headerFields: nil
                )!,
                Data(#"{"choices":[{"message":{"content":"Let's go."}}]}"#.utf8)
            )
        }
        do {
            _ = try await provider.translate(
                translationRequest,
                configuration: customConfiguration
            )
        } catch {
            fail("Custom translation request failed: \(error.localizedDescription)")
        }

        guard let groqEndpoint = try? ProviderEndpoint(
            rawValue: "https://api.groq.com/openai/v1"
        ) else {
            fail("Expected the Groq endpoint fixture to be valid")
        }
        let groqConfiguration = ProviderConfiguration(
            preset: .groq,
            endpoint: groqEndpoint,
            modelID: "qwen/qwen3.6-27b",
            bearerToken: "groq-secret-token"
        )
        StubURLProtocol.handler = { request in
            guard request.url == groqEndpoint.modelsURL,
                  request.httpMethod == "GET",
                  request.value(forHTTPHeaderField: "Authorization") == "Bearer groq-secret-token" else {
                fail("Groq model discovery must use its authenticated OpenAI-compatible endpoint")
            }
            return (
                HTTPURLResponse(
                    url: request.url!,
                    statusCode: 200,
                    httpVersion: nil,
                    headerFields: nil
                )!,
                Data(#"{"object":"list","data":[{"id":"z-model","active":true},{"id":"qwen/qwen3.6-27b","active":true},{"id":"a-model","active":true}]}"#.utf8)
            )
        }
        do {
            let models = try await provider.listModels(configuration: groqConfiguration)
            guard models.map(\.id) == ["a-model", "qwen/qwen3.6-27b", "z-model"] else {
                fail("Groq models must populate the sorted selectable model list")
            }
        } catch {
            fail("Groq model discovery failed: \(error.localizedDescription)")
        }

        StubURLProtocol.handler = { request in
            guard request.url == groqEndpoint.chatCompletionsURL,
                  request.value(forHTTPHeaderField: "Authorization") == "Bearer groq-secret-token",
                  let body = requestBodyData(request),
                  let json = try JSONSerialization.jsonObject(with: body) as? [String: Any],
                  json["model"] as? String == "qwen/qwen3.6-27b",
                  json["max_completion_tokens"] as? Int == 128,
                  json["max_tokens"] == nil,
                  json["reasoning_effort"] as? String == "none",
                  json["temperature"] as? Double == 0.1,
                  json["stream"] as? Bool == false,
                  let messages = json["messages"] as? [[String: String]],
                  messages.count == 2,
                  messages[0]["role"] == "system",
                  messages[0]["content"]?.contains("This is a translation-only task") == true,
                  messages[0]["content"]?.contains("Do not reason") == true,
                  messages[1] == ["role": "user", "content": expectedContextUserMessage] else {
                fail("Groq translation must use its authenticated, non-reasoning chat payload")
            }
            return (
                HTTPURLResponse(
                    url: request.url!,
                    statusCode: 200,
                    httpVersion: nil,
                    headerFields: nil
                )!,
                Data(#"{"choices":[{"message":{"content":"Let's go."}}]}"#.utf8)
            )
        }
        do {
            _ = try await provider.translate(
                translationRequest,
                configuration: groqConfiguration
            )
        } catch {
            fail("Groq subtitle translation failed: \(error.localizedDescription)")
        }

        let alternateGroqConfiguration = ProviderConfiguration(
            preset: .groq,
            endpoint: groqEndpoint,
            modelID: "openai/gpt-oss-20b",
            bearerToken: "groq-secret-token"
        )
        StubURLProtocol.handler = { request in
            guard let body = requestBodyData(request),
                  let json = try JSONSerialization.jsonObject(with: body) as? [String: Any],
                  json["model"] as? String == "openai/gpt-oss-20b",
                  json["reasoning_effort"] == nil else {
                fail("Selectable non-Qwen Groq models must not receive Qwen-only reasoning controls")
            }
            return (
                HTTPURLResponse(
                    url: request.url!,
                    statusCode: 200,
                    httpVersion: nil,
                    headerFields: nil
                )!,
                Data(#"{"choices":[{"message":{"content":"Let's go."}}]}"#.utf8)
            )
        }
        do {
            _ = try await provider.translate(
                translationRequest,
                configuration: alternateGroqConfiguration
            )
        } catch {
            fail("Alternate selectable Groq model request failed: \(error.localizedDescription)")
        }

        print("PASS: Groq model discovery and translation payload")

        StubURLProtocol.handler = { request in
            (
                HTTPURLResponse(
                    url: request.url!,
                    statusCode: 401,
                    httpVersion: nil,
                    headerFields: nil
                )!,
                Data()
            )
        }
        do {
            _ = try await provider.listModels(configuration: configuration)
            fail("Unauthorized model listing must fail")
        } catch let error as TranslationError {
            guard error == .unauthorized else {
                fail("Expected unauthorized, got \(error)")
            }
        } catch {
            fail("Expected TranslationError.unauthorized")
        }

        StubURLProtocol.handler = { request in
            (
                HTTPURLResponse(
                    url: request.url!,
                    statusCode: 200,
                    httpVersion: nil,
                    headerFields: nil
                )!,
                Data(#"{"data":[]}"#.utf8)
            )
        }
        do {
            _ = try await provider.listModels(configuration: configuration)
            fail("An empty model list must fail")
        } catch let error as TranslationError {
            guard error == .noModels else { fail("Expected noModels, got \(error)") }
        } catch {
            fail("Expected TranslationError.noModels")
        }

        StubURLProtocol.handler = { _ in throw URLError(.timedOut) }
        do {
            _ = try await provider.listModels(configuration: configuration)
            fail("A timed-out provider request must fail")
        } catch let error as TranslationError {
            guard error == .timeout else { fail("Expected timeout, got \(error)") }
        } catch {
            fail("Expected TranslationError.timeout")
        }

        StubURLProtocol.handler = { _ in throw URLError(.cannotConnectToHost) }
        do {
            _ = try await provider.listModels(configuration: configuration)
            fail("An unavailable provider must fail")
        } catch let error as TranslationError {
            guard error == .connectionUnavailable else {
                fail("Expected connectionUnavailable, got \(error)")
            }
        } catch {
            fail("Expected TranslationError.connectionUnavailable")
        }

        StubURLProtocol.handler = { _ in throw URLError(.cancelled) }
        do {
            _ = try await provider.listModels(configuration: configuration)
            fail("A cancelled provider request must fail")
        } catch let error as TranslationError {
            guard error == .cancelled else { fail("Expected cancelled, got \(error)") }
        } catch {
            fail("Expected TranslationError.cancelled")
        }

        StubURLProtocol.handler = { request in
            (
                HTTPURLResponse(
                    url: request.url!,
                    statusCode: 404,
                    httpVersion: nil,
                    headerFields: nil
                )!,
                Data(#"{"error":{"message":"model not found","type":"invalid_request_error","code":"model_not_found"}}"#.utf8)
            )
        }
        do {
            _ = try await provider.translate(translationRequest, configuration: configuration)
            fail("A missing translation model must fail")
        } catch let error as TranslationError {
            guard error == .invalidModel else { fail("Expected invalidModel, got \(error)") }
        } catch {
            fail("Expected TranslationError.invalidModel")
        }

        StubURLProtocol.handler = { request in
            (
                HTTPURLResponse(
                    url: request.url!,
                    statusCode: 400,
                    httpVersion: nil,
                    headerFields: nil
                )!,
                Data(#"{"error":{"message":"unsupported parameter","type":"invalid_request_error","code":"unsupported_parameter"}}"#.utf8)
            )
        }
        do {
            _ = try await provider.translate(translationRequest, configuration: configuration)
            fail("A generic bad request must fail")
        } catch let error as TranslationError {
            guard error == .server(statusCode: 400, message: "unsupported parameter") else {
                fail("A non-model 400 must remain a server error, got \(error)")
            }
        } catch {
            fail("Expected a generic TranslationError.server")
        }

        StubURLProtocol.handler = { request in
            (
                HTTPURLResponse(
                    url: request.url!,
                    statusCode: 200,
                    httpVersion: nil,
                    headerFields: nil
                )!,
                Data(#"{"choices":[]}"#.utf8)
            )
        }
        do {
            _ = try await provider.translate(translationRequest, configuration: configuration)
            fail("A malformed translation response must fail")
        } catch let error as TranslationError {
            guard error == .invalidResponse else { fail("Expected invalidResponse, got \(error)") }
        } catch {
            fail("Expected TranslationError.invalidResponse")
        }

        StubURLProtocol.handler = { request in
            (
                HTTPURLResponse(
                    url: request.url!,
                    statusCode: 200,
                    httpVersion: nil,
                    headerFields: nil
                )!,
                Data(#"{"choices":[{"message":{"content":"   "}}]}"#.utf8)
            )
        }
        do {
            _ = try await provider.translate(translationRequest, configuration: configuration)
            fail("An empty translation must fail")
        } catch let error as TranslationError {
            guard error == .emptyTranslation else { fail("Expected emptyTranslation, got \(error)") }
        } catch {
            fail("Expected TranslationError.emptyTranslation")
        }

        print("PASS: provider authentication and error mapping")

        let coordinator = TranslationCoordinator()
        let controlledProvider = ControlledProvider()
        let recorder = SnapshotRecorder()
        let coordinatorLanguageConfiguration = LanguageConfiguration(
            sourceIdentifier: "ja-JP",
            targetIdentifier: "en"
        )
        let makeRequest: (String) -> TranslationRequest = { sourceText in
            TranslationRequest(
                sourceText: sourceText,
                languageConfiguration: coordinatorLanguageConfiguration,
                sourceLanguageName: "Japanese",
                targetLanguageName: "English"
            )
        }
        let firstSessionID = UUID()
        guard await coordinator.startSession(
            firstSessionID,
            commandGeneration: 1,
            bufferConfiguration: TranslationBufferConfiguration(capacity: 3),
            onSnapshot: { snapshot in
                await recorder.append(snapshot)
            }
        ) else {
            fail("The first capture session must start")
        }

        guard await coordinator.submit(
            makeRequest("first subtitle"),
            configuration: configuration,
            provider: controlledProvider,
            commandGeneration: 2
        ) else {
            fail("The first subtitle must enter the translation buffer")
        }
        await controlledProvider.waitForSubmission("first subtitle")
        guard await coordinator.submit(
            makeRequest("second subtitle"),
            configuration: configuration,
            provider: controlledProvider,
            commandGeneration: 3
        ), await coordinator.submit(
            makeRequest("third subtitle"),
            configuration: configuration,
            provider: controlledProvider,
            commandGeneration: 4
        ) else {
            fail("Distinct subtitles must enter the buffer")
        }
        guard await controlledProvider.requests() == ["first subtitle"] else {
            fail("Only one provider request may run at a time")
        }
        guard await controlledProvider.succeed("first subtitle") else {
            fail("The first serial request must be pending")
        }
        await controlledProvider.waitForSubmission("second subtitle")
        guard await controlledProvider.succeed("second subtitle") else {
            fail("The second serial request must be pending")
        }
        await controlledProvider.waitForSubmission("third subtitle")
        guard await controlledProvider.succeed("third subtitle") else {
            fail("The third serial request must be pending")
        }
        await recorder.waitFor(sourceText: "third subtitle", state: .translated)
        guard let orderedSnapshot = await recorder.latest(),
              orderedSnapshot.items.map(\.sourceText) == [
                  "first subtitle", "second subtitle", "third subtitle"
              ],
              orderedSnapshot.items.allSatisfy({ $0.state == .translated }),
              orderedSnapshot.queuedCount == 0 else {
            fail("Three buffered captions must finish in source order")
        }

        let duplicateSubmitted = await coordinator.submit(
            makeRequest("third subtitle"),
            configuration: configuration,
            provider: controlledProvider,
            commandGeneration: 4
        )
        guard !duplicateSubmitted else {
            fail("The same confirmed subtitle must not be submitted twice")
        }

        let overflowSessionID = UUID()
        guard await coordinator.startSession(
            overflowSessionID,
            commandGeneration: 5,
            bufferConfiguration: TranslationBufferConfiguration(capacity: 3),
            onSnapshot: { snapshot in await recorder.append(snapshot) }
        ) else {
            fail("The overflow fixture session must start")
        }
        guard await coordinator.submit(
            makeRequest("active subtitle"),
            configuration: configuration,
            provider: controlledProvider,
            commandGeneration: 6
        ) else { fail("The overflow fixture must accept its active caption") }
        await controlledProvider.waitForSubmission("active subtitle")
        guard await coordinator.submit(
            makeRequest("old waiting subtitle"),
            configuration: configuration,
            provider: controlledProvider,
            commandGeneration: 7
        ) else { fail("The overflow fixture must accept its first waiting caption") }
        guard await coordinator.markStableBlank(commandGeneration: 8) else {
            fail("A stable blank must be accepted without cancelling buffered work")
        }
        guard await coordinator.submit(
            makeRequest("new waiting subtitle"),
            configuration: configuration,
            provider: controlledProvider,
            commandGeneration: 9
        ), await coordinator.submit(
            makeRequest("newest subtitle"),
            configuration: configuration,
            provider: controlledProvider,
            commandGeneration: 10
        ) else {
            fail("New captions must be accepted when the buffer overflows")
        }
        await recorder.waitFor(skippedCount: 1)
        guard let overflowSnapshot = await recorder.latest(),
              overflowSnapshot.items.map(\.sourceText) == [
                  "active subtitle", "new waiting subtitle", "newest subtitle"
              ],
              overflowSnapshot.queuedCount == 3,
              overflowSnapshot.skippedCount == 1 else {
            fail("Overflow must preserve the active item, drop the oldest waiter, and report the skip")
        }

        guard await controlledProvider.succeed("active subtitle") else {
            fail("The active overflow request must remain pending")
        }
        await controlledProvider.waitForSubmission("new waiting subtitle")
        guard await controlledProvider.fail("new waiting subtitle", with: .timeout) else {
            fail("The failure fixture must be pending")
        }
        await controlledProvider.waitForSubmission("newest subtitle")
        guard await controlledProvider.succeed("newest subtitle") else {
            fail("A failure must advance the worker to the next caption")
        }
        await recorder.waitFor(sourceText: "newest subtitle", state: .translated)
        guard let failureSnapshot = await recorder.latest(),
              failureSnapshot.items.map(\.state) == [
                  .translated, .failed(.timeout), .translated
              ],
              failureSnapshot.queuedCount == 0,
              failureSnapshot.skippedCount == 1 else {
            fail("A failed caption must remain recoverable while the serial worker continues")
        }

        guard await coordinator.submit(
            makeRequest("newest subtitle"),
            configuration: configuration,
            provider: controlledProvider,
            commandGeneration: 12,
            resetDuplicateGate: true
        ) else {
            fail("A duplicate subtitle must become eligible again after a stable blank")
        }
        guard !(await coordinator.markStableBlank(commandGeneration: 11)) else {
            fail("A reordered older blank command must not supersede its newer submission")
        }
        await controlledProvider.waitForSubmission("newest subtitle", count: 2)
        guard await controlledProvider.succeed("newest subtitle") else {
            fail("The subtitle repeated after a blank must be pending")
        }
        await controlledProvider.waitForCompletion("newest subtitle", count: 2)

        guard await coordinator.stopSession(overflowSessionID, commandGeneration: 13) else {
            fail("Stopping capture must stop the current translation session")
        }
        guard let stoppedSnapshot = await recorder.latest(),
              stoppedSnapshot.queuedCount == 0,
              stoppedSnapshot.items.allSatisfy({
                  $0.state == .translated || $0.state == .failed(.timeout)
              }) else {
            fail("Stopping capture must preserve finished rows and remove unfinished work")
        }

        let staleSessionID = UUID()
        guard await coordinator.startSession(
            staleSessionID,
            commandGeneration: 14,
            onSnapshot: { snapshot in await recorder.append(snapshot) }
        ) else { fail("The stale-result fixture session must start") }
        guard await coordinator.submit(
            makeRequest("stale provider subtitle"),
            configuration: configuration,
            provider: controlledProvider,
            commandGeneration: 15
        ) else { fail("The stale provider fixture must submit") }
        await controlledProvider.waitForSubmission("stale provider subtitle")
        guard await coordinator.resetForProviderChange(commandGeneration: 16) else {
            fail("A provider reset must invalidate active and waiting work")
        }
        guard await controlledProvider.succeed("stale provider subtitle") else {
            fail("The stale provider request must remain controllable")
        }
        await controlledProvider.waitForCompletion("stale provider subtitle")
        guard let providerResetSnapshot = await recorder.latest(),
              providerResetSnapshot.items.isEmpty,
              providerResetSnapshot.contextGeneration == 16 else {
            fail("A provider change must reject an old completion")
        }

        guard await coordinator.submit(
            makeRequest("old session subtitle"),
            configuration: configuration,
            provider: controlledProvider,
            commandGeneration: 17
        ) else { fail("The old-session fixture must submit") }
        await controlledProvider.waitForSubmission("old session subtitle")
        let secondSessionID = UUID()
        guard await coordinator.startSession(
            secondSessionID,
            commandGeneration: 18,
            onSnapshot: { snapshot in await recorder.append(snapshot) }
        ) else {
            fail("A newer capture session must start")
        }
        guard await controlledProvider.succeed("old session subtitle") else {
            fail("The old-session request must remain controllable")
        }
        await controlledProvider.waitForCompletion("old session subtitle")
        guard await recorder.latest()?.items.isEmpty == true else {
            fail("A result from an older capture session must be discarded")
        }

        guard await coordinator.resetForProviderChange(commandGeneration: 20) else {
            fail("The newest bridge command must be accepted")
        }
        let reorderedOldSubmit = await coordinator.submit(
            makeRequest("newest subtitle"),
            configuration: configuration,
            provider: controlledProvider,
            commandGeneration: 19
        )
        guard !reorderedOldSubmit else {
            fail("A delayed older bridge submit must not supersede a newer command")
        }

        guard await coordinator.stopSession(secondSessionID, commandGeneration: 21) else {
            fail("The current session stop must be accepted")
        }
        guard !(await coordinator.startSession(firstSessionID, commandGeneration: 20)) else {
            fail("A delayed old start must not revive a stopped capture session")
        }
        guard await coordinator.startSession(secondSessionID, commandGeneration: 22) else {
            fail("Capture startup must be able to retry with the newest command generation")
        }
        guard await coordinator.resetForProviderChange(commandGeneration: 24) else {
            fail("The stop-ordering fixture must accept a newer provider reset")
        }
        guard await coordinator.stopSession(secondSessionID, commandGeneration: 23) else {
            fail("A stop must remain authoritative for its session after a newer reset")
        }
        guard await coordinator.startSession(firstSessionID, commandGeneration: 25) else {
            fail("A new capture session must start after the previous one stops")
        }
        guard !(await coordinator.stopSession(secondSessionID, commandGeneration: 26)) else {
            fail("A delayed stop from an old session must not affect the new session")
        }
        guard await coordinator.stopSession(firstSessionID, commandGeneration: 27) else {
            fail("The new capture session must remain active after an old stop is rejected")
        }
        let submissionWithoutSession = await coordinator.submit(
            makeRequest("newest subtitle"),
            configuration: configuration,
            provider: controlledProvider,
            commandGeneration: 28
        )
        guard !submissionWithoutSession else {
            fail("A subtitle must not submit after the session has stopped")
        }
        print("PASS: bounded serial translation coordination")
    }
}

import Foundation
import XCTest
@testable import HoverTranslate

@MainActor
final class TranslationCoordinatorTests: XCTestCase {
    private func makeDefaults() throws -> UserDefaults {
        let suite = "HoverTranslateTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        addTeardownBlock { defaults.removePersistentDomain(forName: suite) }
        return defaults
    }

    func testDisabledSettingPreventsActivationAndCanBeReenabled() async throws {
        let defaults = try makeDefaults()
        defaults.set(false, forKey: "isEnabled")
        var permissionChecks = 0
        var resets = 0
        let coordinator = TranslationCoordinator(
            defaults: defaults,
            input: CaptureInput(
                selection: { .empty },
                wordAt: { _, _ in nil },
                mouseLocation: { .zero },
                requestPermissions: { permissionChecks += 1 },
                resetContent: { resets += 1 }
            )
        )
        defer { coordinator.deactivate() }
        coordinator.activate()
        XCTAssertFalse(coordinator.isActive)
        XCTAssertEqual(permissionChecks, 0)
        coordinator.isEnabled = true
        XCTAssertTrue(coordinator.isActive)
        XCTAssertEqual(permissionChecks, 1)
        coordinator.toggle()
        XCTAssertEqual(resets, 1)
        coordinator.toggle()
        XCTAssertEqual(permissionChecks, 1)
        coordinator.isEnabled = false
        XCTAssertEqual(resets, 2)
        XCTAssertFalse(coordinator.isActive)
        XCTAssertEqual(defaults.bool(forKey: "isEnabled"), false)
    }

    func testStoredPollingIntervalIsUsedOnActivation() async throws {
        let defaults = try makeDefaults()
        defaults.set(1.0, forKey: "pollInterval")
        var selections = 0
        let coordinator = TranslationCoordinator(
            defaults: defaults,
            input: CaptureInput(
                selection: { selections += 1; return .empty },
                wordAt: { _, _ in nil },
                mouseLocation: { .zero }
            )
        )
        coordinator.activate()
        defer { coordinator.deactivate() }
        await waitUntil { selections >= 1 }
        try await Task.sleep(for: .milliseconds(480))
        XCTAssertEqual(selections, 1)
        coordinator.capturePreferences.interval = 0.1
        try await Task.sleep(for: .milliseconds(420))
        XCTAssertGreaterThanOrEqual(selections, 3)
        coordinator.capturePreferences.interval = 1
        await Task.yield()
        let before = selections
        try await Task.sleep(for: .milliseconds(320))
        XCTAssertEqual(selections, before)
        coordinator.deactivate()
        coordinator.capturePreferences.interval = 0.1
        try await Task.sleep(for: .milliseconds(250))
        XCTAssertEqual(selections, before)
        XCTAssertEqual(defaults.double(forKey: "pollInterval"), 0.1, accuracy: 0.001)
    }

    func testCaptureChangesApplyToTheSamePointAndPersistAcrossLaunches() async throws {
        let defaults = try makeDefaults()
        defaults.set(600, forKey: "captureWidth")
        defaults.set(180, forKey: "captureHeight")
        defaults.set(1.0, forKey: "pollInterval")
        var sizes: [CGSize] = []
        let coordinator = TranslationCoordinator(
            defaults: defaults,
            input: CaptureInput(
                selection: { .empty },
                wordAt: { _, size in sizes.append(size); return nil },
                mouseLocation: { .zero }
            )
        )
        coordinator.activate()
        defer { coordinator.deactivate() }
        await waitUntil { sizes.count == 1 }
        coordinator.capturePreferences.width = 800
        coordinator.capturePreferences.height = 60
        coordinator.requestCapture()
        await waitUntil { sizes.count == 2 }
        XCTAssertEqual(sizes, [CGSize(width: 600, height: 180), CGSize(width: 800, height: 60)])
        XCTAssertEqual(CapturePreferences(defaults: defaults), coordinator.capturePreferences)
        coordinator.deactivate()
        coordinator.capturePreferences.width = 250
        coordinator.requestCapture()
        await Task.yield()
        XCTAssertEqual(sizes.count, 2)
        XCTAssertEqual(CapturePreferences(defaults: defaults).width, 250)
    }

    func testChangingSizeDuringRecognitionDiscardsThePreviousImage() async throws {
        var pending: CheckedContinuation<Void, Never>?
        var requests: [String] = []
        let service = TranslationService { request in
            requests.append(request.url!.query!)
            return self.reply(request, "done")
        }
        let coordinator = TranslationCoordinator(
            defaults: try makeDefaults(), service: service,
            input: CaptureInput(
                selection: { .empty },
                wordAt: { _, size in
                    if size.width == 400 { await withCheckedContinuation { pending = $0 } }
                    return .init(text: size.width == 400 ? "old" : "new",
                                 bounds: CGRect(x: 0, y: 0, width: 80, height: 30))
                },
                mouseLocation: { CGPoint(x: 10, y: 10) }
            )
        )
        coordinator.activate()
        defer { coordinator.deactivate() }
        await waitUntil { pending != nil }
        let first = try XCTUnwrap(pending)
        coordinator.capturePreferences.width = 500
        coordinator.requestCapture()
        await waitUntil { requests.count == 1 }
        first.resume()
        try await Task.sleep(for: .milliseconds(30))
        XCTAssertEqual(requests.count, 1)
        XCTAssertTrue(requests.first?.contains("q=new") == true)
    }

    func testInvalidStoredValuesCannotEnlargeCapturesOrScheduleABusyLoop() throws {
        let defaults = try makeDefaults()
        defaults.set(45_000, forKey: "captureWidth")
        defaults.set(-50, forKey: "captureHeight")
        defaults.set(false, forKey: "pollInterval")
        var options = CapturePreferences(defaults: defaults)
        XCTAssertEqual(options.size, CGSize(width: 400, height: 120))
        XCTAssertEqual(options.interval, 0.2)
        options.width = .infinity
        options.height = .nan
        options.interval = 0
        XCTAssertEqual(options.size, CGSize(width: 400, height: 120))
        XCTAssertEqual(options.interval, 0.2)
        XCTAssertEqual(defaults.integer(forKey: "captureWidth"), 45_000)
    }

    private func waitUntil(_ condition: () -> Bool, file: StaticString = #filePath, line: UInt = #line) async {
        let deadline = ContinuousClock.now + .seconds(2)
        while !condition(), ContinuousClock.now < deadline { await Task.yield() }
        XCTAssertTrue(condition(), "Timed out waiting for a capture", file: file, line: line)
    }

    private func reply(_ request: URLRequest, _ text: String) -> (Data, URLResponse) {
        let body = try! JSONSerialization.data(withJSONObject: [[[text]]])
        return (body, HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
    }

    func testNewSelectionReplacesSlowRequestAndDeselectHidesAtSamePoint() async throws {
        var selection: String? = "first"
        var first: CheckedContinuation<Void, Never>?
        var resumeCompleted = false
        var presented: [TranslationResult] = []
        var hides = 0
        var ocrCount = 0
        let service = TranslationService { request in
            if request.url!.query!.contains("q=first") {
                await withCheckedContinuation { first = $0 }
                resumeCompleted = true
                throw URLError(.timedOut)
            }
            return self.reply(request, "latest")
        }
        let coordinator = TranslationCoordinator(
            defaults: try makeDefaults(), service: service,
            input: CaptureInput(
                selection: { Selection(selection) },
                wordAt: { _, _ in ocrCount += 1; return nil },
                mouseLocation: { .zero }
            )
        )
        coordinator.capturePreferences.interval = 1.0
        coordinator.onShowOverlay = { _, result in presented.append(result) }
        coordinator.onHideOverlay = { hides += 1 }
        coordinator.activate()
        defer { coordinator.deactivate() }
        await waitUntil { first != nil }
        let pending = try XCTUnwrap(first)
        selection = "second"
        coordinator.requestCapture()
        await waitUntil { presented.last?.translatedText == "latest" }
        pending.resume()
        await waitUntil { resumeCompleted }
        XCTAssertEqual(presented.map(\.originalText), ["first", "second", "second"])
        XCTAssertEqual(presented.map(\.isLoading), [true, true, false])
        XCTAssertEqual(ocrCount, 0)
        selection = nil
        coordinator.requestCapture()
        await waitUntil { hides == 1 && ocrCount == 1 }
        XCTAssertEqual(presented.last?.translatedText, "latest")
    }

    func testChangingLanguageReusesInputAndDisablingCancelsPendingWork() async throws {
        let defaults = try makeDefaults()
        var requests = 0
        var selectionReads = 0
        var waiting: CheckedContinuation<Void, Never>?
        var returned = false
        var presented: [TranslationResult] = []
        var hides = 0
        let service = TranslationService { request in
            requests += 1
            if requests > 1 {
                XCTAssertTrue(request.url!.query!.contains("tl=ja"))
                await withCheckedContinuation { waiting = $0 }
                returned = true
            }
            return self.reply(request, "translated")
        }
        let coordinator = TranslationCoordinator(
            defaults: defaults, service: service,
            input: CaptureInput(
                selection: { selectionReads += 1; return .text("same") },
                wordAt: { _, _ in XCTFail("Unexpected OCR"); return nil },
                mouseLocation: { .zero }
            )
        )
        coordinator.capturePreferences.interval = 1.0
        coordinator.onShowOverlay = { _, result in presented.append(result) }
        coordinator.onHideOverlay = { hides += 1 }
        coordinator.activate()
        defer { coordinator.deactivate() }
        await waitUntil { presented.last?.translatedText == "translated" }
        coordinator.targetLanguageCode = "ja"
        await waitUntil { waiting != nil }
        let pending = try XCTUnwrap(waiting)
        XCTAssertEqual(selectionReads, 1)
        XCTAssertEqual(defaults.string(forKey: "targetLanguage"), "ja")
        coordinator.isEnabled = false
        pending.resume()
        await waitUntil { returned }
        XCTAssertEqual(hides, 1)
        XCTAssertEqual(presented.map(\.isLoading), [true, false, true])
        XCTAssertFalse(coordinator.isActive)
    }

    func testSlowOCRDoesNotRestoreAnOldSessionAfterQuickPauseAndResume() async throws {
        var pending: CheckedContinuation<Void, Never>?
        var ocrReturned = false
        var selection: String?
        var output: [String] = []
        let service = TranslationService { request in
            XCTAssertFalse(request.url!.query!.contains("q=old"))
            return self.reply(request, "current")
        }
        let coordinator = TranslationCoordinator(
            defaults: try makeDefaults(), service: service,
            input: CaptureInput(
                selection: { Selection(selection) },
                wordAt: { _, _ in
                    await withCheckedContinuation { pending = $0 }
                    ocrReturned = true
                    return .init(text: "old", bounds: CGRect(x: 0, y: 0, width: 50, height: 20))
                },
                mouseLocation: { CGPoint(x: 10, y: 10) }
            )
        )
        coordinator.capturePreferences.interval = 1.0
        coordinator.onShowOverlay = { _, result in output.append(result.originalText) }
        coordinator.activate()
        defer { coordinator.deactivate() }
        await waitUntil { pending != nil }
        let previous = try XCTUnwrap(pending)
        coordinator.deactivate()
        selection = "new"
        coordinator.activate()
        await waitUntil { output == ["new", "new"] }
        previous.resume()
        await waitUntil { ocrReturned }
        XCTAssertEqual(output, ["new", "new"])
    }

    func testStableCursorSkipsOCRAndMovingAwayDoesNotTranslateDistantText() async throws {
        var point = CGPoint(x: 10, y: 10)
        var ocrCount = 0
        var reads = 0
        var requests = 0
        var hides = 0
        var results = 0
        let service = TranslationService { request in
            requests += 1
            return self.reply(request, "result")
        }
        let coordinator = TranslationCoordinator(
            defaults: try makeDefaults(), service: service,
            input: CaptureInput(
                selection: { reads += 1; return .empty },
                wordAt: { _, _ in
                    ocrCount += 1
                    return .init(text: "word", bounds: CGRect(x: 0, y: 0, width: 100, height: 20))
                },
                mouseLocation: { point }
            )
        )
        coordinator.capturePreferences.interval = 1.0
        coordinator.onShowOverlay = { _, result in if !result.isLoading { results += 1 } }
        coordinator.onHideOverlay = { hides += 1 }
        coordinator.activate()
        defer { coordinator.deactivate() }
        await waitUntil { results == 1 }
        point = CGPoint(x: 80, y: 10)
        coordinator.requestCapture()
        await waitUntil { reads == 3 } // One extra check before sending a recognized word.
        XCTAssertEqual(ocrCount, 1)
        point = CGPoint(x: 210, y: 90)
        coordinator.requestCapture()
        await waitUntil { ocrCount == 2 && hides == 1 }
        coordinator.requestCapture()
        await waitUntil { reads == 5 }
        XCTAssertEqual(ocrCount, 2)
        XCTAssertEqual(requests, 1)
        XCTAssertEqual(results, 1)
    }

    func testSelectionMadeDuringSlowRecognitionTakesPriorityBeforeAnyRequest() async throws {
        var selection: String?
        var pending: CheckedContinuation<Void, Never>?
        var requests: [String] = []
        let service = TranslationService { request in
            let components = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)
            requests.append(components?.queryItems?.first { $0.name == "q" }?.value ?? "")
            return self.reply(request, "done")
        }
        let coordinator = TranslationCoordinator(
            defaults: try makeDefaults(), service: service,
            input: CaptureInput(
                selection: { Selection(selection) },
                wordAt: { _, _ in
                    await withCheckedContinuation { pending = $0 }
                    return .init(text: "stale", bounds: CGRect(x: 0, y: 0, width: 100, height: 30))
                },
                mouseLocation: { CGPoint(x: 20, y: 15) }
            )
        )
        coordinator.capturePreferences.interval = 1
        coordinator.activate()
        defer { coordinator.deactivate() }
        await waitUntil { pending != nil }
        selection = "latest selection"
        try XCTUnwrap(pending).resume()
        await waitUntil { requests.count == 1 }
        XCTAssertEqual(requests, ["latest selection"])
    }

    func testSecureFocusAndProtectedPointerNeverReadOrTranslateText() async throws {
        var secure = true
        var protectedFocus = true
        var checks = 0
        var hitTests = 0
        var textReads = 0
        let input = CaptureInput(
            selection: {
                checks += 1
                return SelectionDetector.selection(subrole: protectedFocus ? "AXSecureTextField" : "AXSearchField") {
                    textReads += 1
                    return nil
                }
            },
            wordAt: { _, _ in XCTFail("OCR on protected input"); return nil },
            mouseLocation: { .zero },
            secureInput: { secure },
            permitsHover: { _ in hitTests += 1; return false }
        )
        let service = TranslationService { _ in XCTFail("Protected text submitted"); throw CancellationError() }
        let coordinator = TranslationCoordinator(defaults: try makeDefaults(), service: service, input: input)
        coordinator.onShowOverlay = { _, _ in XCTFail("Protected text displayed") }
        coordinator.capturePreferences.interval = 1
        coordinator.activate()
        defer { coordinator.deactivate() }
        coordinator.requestCapture(force: true)
        await Task.yield()
        XCTAssertEqual(checks, 0)
        secure = false
        coordinator.requestCapture(force: true)
        await waitUntil { checks == 1 }
        XCTAssertEqual(hitTests, 0)
        XCTAssertEqual(textReads, 0)
        protectedFocus = false
        coordinator.requestCapture(force: true)
        await waitUntil { hitTests == 1 }
        XCTAssertEqual(textReads, 1)
        XCTAssertEqual(SelectionDetector.selection(subrole: nil) { "  test  " }, .text("test"))
        XCTAssertEqual(SelectionDetector.topLeftPoint(CGPoint(x: -301, y: 1175), primaryHeight: 1080),
                       CGPoint(x: -301, y: -95))
    }

    func testDraggingOnlySubmitsTheFinalSelectionAndClearsProtectedResults() async throws {
        var dragging = true
        var selection = Selection.empty
        var reads = 0
        var requests = 0
        var shown: [String] = []
        var hides = 0
        let service = TranslationService { request in
            requests += 1
            XCTAssertTrue(request.url!.query!.contains("q=final"))
            return self.reply(request, "finished")
        }
        let input = CaptureInput(
            selection: { reads += 1; return selection },
            wordAt: { _, _ in XCTFail("Unexpected capture"); return nil },
            mouseLocation: { .zero },
            dragging: { dragging }
        )
        let coordinator = TranslationCoordinator(defaults: try makeDefaults(), service: service, input: input)
        coordinator.onShowOverlay = { _, result in shown.append(result.originalText) }
        coordinator.onHideOverlay = { hides += 1 }
        coordinator.capturePreferences.interval = 1
        coordinator.activate()
        defer { coordinator.deactivate() }
        for suffix in 0..<50 {
            selection = .text("draft \(suffix)")
            coordinator.requestCapture()
            await Task.yield()
        }
        XCTAssertEqual(reads, 0)
        XCTAssertEqual(requests, 0)
        selection = .text("final")
        dragging = false
        coordinator.requestCapture()
        await waitUntil { shown.count == 2 }
        XCTAssertEqual(shown, ["final", "final"])
        XCTAssertEqual(requests, 1)
        dragging = true
        coordinator.interactingWithOverlay = { true }
        coordinator.requestCapture()
        await waitUntil { reads == 2 }
        XCTAssertEqual(hides, 0)
        dragging = false
        selection = .protected
        coordinator.requestCapture()
        await waitUntil { hides == 1 }
        coordinator.targetLanguageCode = "ja"
        await Task.yield()
        XCTAssertEqual(requests, 1)
    }

    func testProtectedInputDuringOCRDiscardsTheResultWithoutSendingIt() async throws {
        var secure = false
        var pending: CheckedContinuation<Void, Never>?
        var returned = false
        let service = TranslationService { _ in XCTFail("Unexpected network request"); throw CancellationError() }
        let input = CaptureInput(
            selection: { .empty },
            wordAt: { _, _ in
                await withCheckedContinuation { pending = $0 }
                returned = true
                return .init(text: "discard", bounds: CGRect(x: 0, y: 0, width: 40, height: 20))
            },
            mouseLocation: { .zero },
            secureInput: { secure }
        )
        let coordinator = TranslationCoordinator(defaults: try makeDefaults(), service: service, input: input)
        coordinator.onShowOverlay = { _, _ in XCTFail("Unexpected result") }
        coordinator.activate()
        defer { coordinator.deactivate() }
        await waitUntil { pending != nil }
        secure = true
        try XCTUnwrap(pending).resume()
        await waitUntil { returned }
        try await Task.sleep(for: .milliseconds(30))
    }

    func testPronunciationStopsOnReleasePauseAndProtectedSelection() async throws {
        var calls: [String] = []
        var selection: Selection = .text("first")
        var reads = 0
        let service = TranslationService { self.reply($0, "done") }
        let input = CaptureInput(
            selection: { reads += 1; return selection },
            wordAt: { _, _ in XCTFail("Unexpected OCR"); return nil },
            mouseLocation: { .zero }
        )
        let speech = Pronunciation(speak: { calls.append($0) }, stop: { calls.append("stop") })
        let coordinator = TranslationCoordinator(
            defaults: try makeDefaults(), service: service, input: input, pronunciation: speech
        )
        coordinator.capturePreferences.interval = 1
        coordinator.beginPronunciation()
        XCTAssertTrue(calls.isEmpty)
        coordinator.activate()
        defer { coordinator.deactivate() }
        await waitUntil { reads == 1 }
        coordinator.beginPronunciation()
        coordinator.beginPronunciation()
        await waitUntil { calls == ["first"] }
        coordinator.requestCapture()
        await waitUntil { reads == 3 }
        XCTAssertEqual(calls, ["first"])
        selection = .text("second")
        coordinator.requestCapture()
        await waitUntil { calls.count == 3 }
        XCTAssertEqual(calls, ["first", "stop", "second"])
        coordinator.endPronunciation()
        XCTAssertEqual(calls.last, "stop")
        coordinator.beginPronunciation()
        await waitUntil { calls.count == 5 }
        selection = .protected
        coordinator.requestCapture()
        await waitUntil { calls.count == 6 }
        selection = .text("third")
        coordinator.requestCapture()
        await waitUntil { reads == 7 }
        XCTAssertEqual(calls, ["first", "stop", "second", "stop", "second", "stop"])
        coordinator.beginPronunciation()
        await waitUntil { calls.count == 7 }
        coordinator.deactivate()
        XCTAssertEqual(calls.suffix(2), ["third", "stop"])
    }

    func testHoldingOptionDuringPendingEmptyCaptureRetriesOnlyWhileHeld() async throws {
        for release in [true, false] {
            var pending: CheckedContinuation<Void, Never>?
            var calls: [String] = []
            var visits = 0
            let service = TranslationService { self.reply($0, "translated") }
            let input = CaptureInput(
                selection: { .empty },
                wordAt: { _, _ in
                    visits += 1
                    if visits == 1 {
                        await withCheckedContinuation { pending = $0 }
                        return nil
                    }
                    return .init(text: "focus", bounds: CGRect(x: 0, y: 0, width: 90, height: 30))
                },
                mouseLocation: { .zero }
            )
            let coordinator = TranslationCoordinator(
                defaults: try makeDefaults(), service: service, input: input,
                pronunciation: Pronunciation(speak: { calls.append($0) }, stop: { calls.append("stop") })
            )
            coordinator.capturePreferences.interval = 1
            coordinator.activate()
            defer { coordinator.deactivate() }
            await waitUntil { pending != nil }
            coordinator.beginPronunciation()
            if release { coordinator.endPronunciation() }
            try XCTUnwrap(pending).resume()
            if !release { await waitUntil { calls == ["focus"] } }
            try await Task.sleep(for: .milliseconds(30))
            XCTAssertEqual(visits, release ? 1 : 2)
            XCTAssertEqual(calls, release ? [] : ["focus"])
        }
    }

    func testScrollBurstAndAppSwitchRefreshOnceWithoutPointerMovement() async throws {
        var captures = 0
        var resets = 0
        var hides = 0
        var results: [String] = []
        let service = TranslationService { self.reply($0, "done") }
        let input = CaptureInput(
            selection: { .empty },
            wordAt: { _, _ in
                captures += 1
                return .init(text: "word \(captures)", bounds: CGRect(x: 0, y: 0, width: 200, height: 24))
            },
            mouseLocation: { CGPoint(x: 40, y: 10) },
            resetContent: { resets += 1 }
        )
        let coordinator = TranslationCoordinator(defaults: try makeDefaults(), service: service, input: input)
        coordinator.capturePreferences.interval = 1
        coordinator.onShowOverlay = { _, result in
            XCTAssertFalse(result.isSelection)
            if !result.isLoading { results.append(result.originalText) }
        }
        coordinator.onHideOverlay = { hides += 1 }
        coordinator.activate()
        defer { coordinator.deactivate() }
        await waitUntil { results.count == 1 }
        for _ in 0..<200 {
            coordinator.inputChanged(.scroll)
            coordinator.requestCapture()
        }
        XCTAssertEqual(hides, 1)
        XCTAssertEqual(captures, 1)
        XCTAssertEqual(resets, 0)
        try await Task.sleep(for: .milliseconds(180))
        coordinator.requestCapture()
        await waitUntil { results.count == 2 }
        coordinator.inputChanged(.displayOrApp)
        XCTAssertEqual(resets, 1)
        XCTAssertEqual(hides, 2)
        try await Task.sleep(for: .milliseconds(180))
        coordinator.requestCapture()
        await waitUntil { results.count == 3 }
        XCTAssertEqual(captures, 3)
        XCTAssertEqual(results, ["word 1", "word 2", "word 3"])
        coordinator.deactivate()
        coordinator.inputChanged(.scroll)
        coordinator.requestCapture()
        await Task.yield()
        XCTAssertEqual(captures, 3)
    }

    func testOversizedSelectionIsNotSentSpokenOrHeldInTheOverlay() async throws {
        var reads = 0
        var hides = 0
        var shown: [String] = []
        var selection = Selection(String(repeating: "sample", count: 5000))
        XCTAssertEqual(selection, .tooLong)
        let input = CaptureInput(
            selection: { reads += 1; return selection },
            wordAt: { _, _ in XCTFail("Unexpected OCR"); return nil },
            mouseLocation: { .zero }
        )
        let service = TranslationService { _ in XCTFail("Unexpected upload"); throw CancellationError() }
        let coordinator = TranslationCoordinator(
            defaults: try makeDefaults(), service: service, input: input,
            pronunciation: Pronunciation(speak: { _ in XCTFail("Unexpected speech") }, stop: {})
        )
        coordinator.onShowOverlay = { _, result in shown.append(result.originalText) }
        coordinator.onHideOverlay = { hides += 1 }
        coordinator.capturePreferences.interval = 1
        coordinator.activate()
        defer { coordinator.deactivate() }
        await waitUntil { reads == 1 }
        coordinator.beginPronunciation()
        await waitUntil { reads == 2 }
        XCTAssertEqual(shown, ["未送出文字"])
        selection = .protected
        coordinator.requestCapture()
        await waitUntil { hides == 1 }
    }

    func testNewSelectionCanFinishWhileTheVisionModelIsStillStarting() async throws {
        var selection = Selection.empty
        var pending: CheckedContinuation<Void, Never>?
        var ocrFinished = false
        var texts: [String] = []
        let service = TranslationService { self.reply($0, "translated") }
        let input = CaptureInput(
            selection: { selection },
            wordAt: { _, _ in
                await withCheckedContinuation { pending = $0 }
                ocrFinished = true
                return .init(text: "old", bounds: CGRect(x: 0, y: 0, width: 70, height: 30))
            },
            mouseLocation: { .zero }
        )
        let coordinator = TranslationCoordinator(defaults: try makeDefaults(), service: service, input: input)
        coordinator.capturePreferences.interval = 1
        coordinator.onShowOverlay = { _, result in
            if !result.isLoading { texts.append(result.originalText) }
        }
        coordinator.activate()
        defer { coordinator.deactivate() }
        await waitUntil { pending != nil }
        selection = .text("keyboard selection")
        coordinator.requestCapture()
        let deadline = ContinuousClock.now + .milliseconds(250)
        while texts.isEmpty && ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(5)) }
        XCTAssertEqual(texts, ["keyboard selection"])
        XCTAssertFalse(ocrFinished)
        try XCTUnwrap(pending).resume()
        await waitUntil { ocrFinished }
        try await Task.sleep(for: .milliseconds(20))
        XCTAssertEqual(texts, ["keyboard selection"])
    }

    func testRecognitionFinishingMidLookupRequiresANewerSelectionCheck() async throws {
        var pendingWord: CheckedContinuation<Void, Never>?
        var pendingSelection: CheckedContinuation<Void, Never>?
        var recognitionFinished = false
        var reads = 0
        var submissions: [String] = []
        let service = TranslationService { request in
            let url = try XCTUnwrap(request.url)
            let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
            submissions.append(components?.queryItems?.first { $0.name == "q" }?.value ?? "")
            return self.reply(request, "done")
        }
        let input = CaptureInput(
            selection: {
                reads += 1
                if reads == 1 { return .empty }
                if reads == 2 {
                    await withCheckedContinuation { pendingSelection = $0 }
                    return .empty
                }
                return .text("new")
            },
            wordAt: { _, _ in
                await withCheckedContinuation { pendingWord = $0 }
                recognitionFinished = true
                return .init(text: "old", bounds: CGRect(x: 0, y: 0, width: 45, height: 20))
            },
            mouseLocation: { .zero }
        )
        let coordinator = TranslationCoordinator(defaults: try makeDefaults(), service: service, input: input)
        coordinator.capturePreferences.interval = 1
        coordinator.activate()
        defer { coordinator.deactivate() }
        await waitUntil { pendingWord != nil }
        coordinator.requestCapture()
        await waitUntil { pendingSelection != nil }
        try XCTUnwrap(pendingWord).resume()
        await waitUntil { recognitionFinished }
        XCTAssertTrue(submissions.isEmpty)
        try XCTUnwrap(pendingSelection).resume()
        await waitUntil { submissions.count == 1 }
        XCTAssertEqual(submissions, ["new"])
        XCTAssertEqual(reads, 3)
    }
}

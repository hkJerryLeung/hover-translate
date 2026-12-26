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
        let coordinator = TranslationCoordinator(
            defaults: defaults, selectedText: { nil }, wordAt: { _, _ in nil }, mouseLocation: { .zero }
        )
        defer { coordinator.deactivate() }
        coordinator.activate()
        XCTAssertFalse(coordinator.isActive)
        coordinator.isEnabled = true
        XCTAssertTrue(coordinator.isActive)
        coordinator.isEnabled = false
        XCTAssertFalse(coordinator.isActive)
        XCTAssertEqual(defaults.bool(forKey: "isEnabled"), false)
    }

    func testStoredPollingIntervalIsUsedOnActivation() async throws {
        let defaults = try makeDefaults()
        defaults.set(1.0, forKey: "pollInterval")
        var selections = 0
        let coordinator = TranslationCoordinator(
            defaults: defaults, selectedText: { selections += 1; return nil },
            wordAt: { _, _ in nil }, mouseLocation: { .zero }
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
            defaults: defaults, selectedText: { nil },
            wordAt: { _, size in sizes.append(size); return nil }, mouseLocation: { .zero }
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
            defaults: try makeDefaults(), service: service, selectedText: { nil },
            wordAt: { _, size in
                if size.width == 400 { await withCheckedContinuation { pending = $0 } }
                return .init(text: size.width == 400 ? "old" : "new",
                             bounds: CGRect(x: 0, y: 0, width: 80, height: 30))
            }, mouseLocation: { CGPoint(x: 10, y: 10) }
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
            defaults: try makeDefaults(), service: service, selectedText: { selection },
            wordAt: { _, _ in ocrCount += 1; return nil }, mouseLocation: { .zero }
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
            selectedText: { selectionReads += 1; return "same" },
            wordAt: { _, _ in XCTFail("Unexpected OCR"); return nil }, mouseLocation: { .zero }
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
            defaults: try makeDefaults(), service: service, selectedText: { selection },
            wordAt: { _, _ in
                await withCheckedContinuation { pending = $0 }
                ocrReturned = true
                return .init(text: "old", bounds: CGRect(x: 0, y: 0, width: 50, height: 20))
            }, mouseLocation: { CGPoint(x: 10, y: 10) }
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
            defaults: try makeDefaults(), service: service, selectedText: { reads += 1; return nil },
            wordAt: { _, _ in
                ocrCount += 1
                return .init(text: "word", bounds: CGRect(x: 0, y: 0, width: 100, height: 20))
            }, mouseLocation: { point }
        )
        coordinator.capturePreferences.interval = 1.0
        coordinator.onShowOverlay = { _, result in if !result.isLoading { results += 1 } }
        coordinator.onHideOverlay = { hides += 1 }
        coordinator.activate()
        defer { coordinator.deactivate() }
        await waitUntil { results == 1 }
        point = CGPoint(x: 80, y: 10)
        coordinator.requestCapture()
        await waitUntil { reads == 2 }
        XCTAssertEqual(ocrCount, 1)
        point = CGPoint(x: 210, y: 90)
        coordinator.requestCapture()
        await waitUntil { ocrCount == 2 && hides == 1 }
        coordinator.requestCapture()
        await waitUntil { reads == 4 }
        XCTAssertEqual(ocrCount, 2)
        XCTAssertEqual(requests, 1)
        XCTAssertEqual(results, 1)
    }
}

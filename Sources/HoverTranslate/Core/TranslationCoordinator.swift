import Foundation
import AppKit
import AVFoundation
import Combine

struct TranslationResult {
    let originalText: String
    let translatedText: String
    let isLoading: Bool
    var isSelection = true
}

@MainActor
final class TranslationCoordinator: ObservableObject {
    struct HoverWord {
        let text: String
        let bounds: CGRect
    }

    private struct Reading {
        let text: String
        let at: CGPoint
        // A selection stays visible until the selection changes. A hover is
        // tied to its actual word, even when both contain identical text.
        let wordBounds: CGRect?
    }

    @Published var isEnabled: Bool {
        didSet {
            guard isEnabled != oldValue else { return }
            defaults.set(isEnabled, forKey: "isEnabled")
            if isEnabled { activate() } else { deactivate() }
        }
    }
    @Published private(set) var isActive = false
    @Published var capturePreferences: CapturePreferences {
        didSet {
            guard capturePreferences != oldValue else { return }
            capturePreferences.save(changesFrom: oldValue, to: defaults)
            guard isActive else { return }
            if oldValue.interval != capturePreferences.interval { schedulePolling() }
            if oldValue.size != capturePreferences.size {
                captureTask?.cancel()
                captureTask = nil
                lastCaptureLocation = nil
                if reading?.wordBounds != nil { clearReading() }
            }
        }
    }
    @Published var targetLanguageCode: String {
        didSet {
            guard targetLanguageCode != oldValue else { return }
            defaults.set(targetLanguageCode, forKey: "targetLanguage")
            translationService.setTargetLanguage(code: targetLanguageCode)
            if isActive, let reading { translate(reading) }
        }
    }

    var onShowOverlay: ((CGPoint, TranslationResult) -> Void)?
    var onHideOverlay: (() -> Void)?

    private let defaults: UserDefaults
    private let screenCapture = ScreenCapture()
    private let selectionDetector = SelectionDetector()
    private let hotkeyManager = HotkeyManager()
    private let translationService: TranslationService
    private let selectedText: () async -> String?
    private let wordAt: (CGPoint, CGSize) async throws -> HoverWord?
    private let mouseLocation: () -> CGPoint
    private var speechSynth: AVSpeechSynthesizer?
    private var isOptionHeld = false
    private var lastSpokenText = ""

    private var pollTimer: Timer?
    private var captureTask: Task<Void, Never>?
    private var translationTask: Task<Void, Never>?
    private var reading: Reading?
    private var lastCaptureLocation: CGPoint?

    private let minMouseMovement: CGFloat = 15
    private let wordLeaveMargin: CGFloat = 8

    init(
        defaults: UserDefaults = .standard,
        service: TranslationService? = nil,
        selectedText: (() async -> String?)? = nil,
        wordAt: ((CGPoint, CGSize) async throws -> HoverWord?)? = nil,
        mouseLocation: (() -> CGPoint)? = nil
    ) {
        self.defaults = defaults
        capturePreferences = CapturePreferences(defaults: defaults)
        translationService = service ?? TranslationService()
        self.selectedText = selectedText ?? { [selectionDetector] in
            await selectionDetector.getSelectedText()
        }
        self.wordAt = wordAt ?? { [screenCapture, recognizer = TextRecognizer()] point, size in
            guard let capture = try await screenCapture.capture(around: point, size: size) else { return nil }
            let words = try await recognizer.recognizeWords(in: capture.image)
            guard let closest = capture.region.closestWord(in: words) else { return nil }
            return HoverWord(text: closest.word, bounds: capture.region.globalRect(closest.boundingBox))
        }
        self.mouseLocation = mouseLocation ?? { [tracker = MouseTracker()] in tracker.currentLocation }
        targetLanguageCode = defaults.string(forKey: "targetLanguage") ?? "zh-Hant"
        isEnabled = defaults.object(forKey: "isEnabled") as? Bool ?? true
        translationService.setTargetLanguage(code: targetLanguageCode)
    }

    func start() {
        if !screenCapture.checkPermission() { screenCapture.requestPermission() }
        if !selectionDetector.checkPermission() { selectionDetector.requestPermission() }

        hotkeyManager.onOptionKeyDown = { [weak self] in
            guard let self, self.isActive else { return }
            self.isOptionHeld = true
            self.lastSpokenText = ""
            self.requestCapture(force: true)
        }
        hotkeyManager.onOptionKeyUp = { [weak self] in
            self?.isOptionHeld = false
            self?.speechSynth?.stopSpeaking(at: .immediate)
        }
        hotkeyManager.onToggle = { [weak self] in self?.toggle() }
        hotkeyManager.startListening()
    }

    func stop() {
        deactivate()
        hotkeyManager.stopListening()
    }

    func toggle() {
        if !isEnabled { isEnabled = true }
        else if isActive { deactivate() }
        else { activate() }
    }

    func activate() {
        guard isEnabled, !isActive else { return }
        isActive = true
        requestCapture()
        schedulePolling()
    }

    private func schedulePolling() {
        pollTimer?.invalidate()
        pollTimer = Timer.scheduledTimer(withTimeInterval: capturePreferences.interval, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.requestCapture() }
        }
    }

    func deactivate() {
        isActive = false
        pollTimer?.invalidate()
        pollTimer = nil
        captureTask?.cancel()
        captureTask = nil
        clearReading()
        translationService.clearCache()
        isOptionHeld = false
        lastSpokenText = ""
        speechSynth?.stopSpeaking(at: .immediate)
    }

    private func clearReading() {
        translationTask?.cancel()
        translationTask = nil
        lastCaptureLocation = nil
        if reading != nil { onHideOverlay?() }
        reading = nil
    }

    // A slow translation must not block the next selection or pointer update.
    func requestCapture(force: Bool = false) {
        guard isActive, captureTask == nil else { return }
        captureTask = Task { [weak self] in
            guard let self, !Task.isCancelled else { return }
            await self.capture(force: force)
            if !Task.isCancelled { self.captureTask = nil }
        }
    }

    private func capture(force: Bool) async {
        let selection = await selectedText()?.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isActive, !Task.isCancelled else { return }
        let point = mouseLocation()
        if let selection, selection.count >= 2 {
            if reading?.wordBounds != nil || reading?.text != selection {
                translate(Reading(text: selection, at: point, wordBounds: nil))
            }
            speakIfRequested(selection)
            return
        }

        if let reading {
            if let bounds = reading.wordBounds, isNear(point, bounds) {
                speakIfRequested(reading.text)
                return
            }
            clearReading()
        }
        if !force, let last = lastCaptureLocation,
           hypot(point.x - last.x, point.y - last.y) < minMouseMovement { return }
        lastCaptureLocation = point

        guard let word = try? await wordAt(point, capturePreferences.size), isActive, !Task.isCancelled,
              word.text.count >= 2, isNear(point, word.bounds),
              isNear(mouseLocation(), word.bounds) else { return }
        translate(Reading(text: word.text, at: point, wordBounds: word.bounds))
        speakIfRequested(word.text)
    }

    private func isNear(_ point: CGPoint, _ bounds: CGRect) -> Bool {
        bounds.insetBy(dx: -wordLeaveMargin, dy: -wordLeaveMargin).contains(point)
    }

    private func translate(_ next: Reading) {
        translationTask?.cancel()
        reading = next
        onShowOverlay?(next.at, TranslationResult(
            originalText: next.text, translatedText: "翻譯中...", isLoading: true, isSelection: next.wordBounds == nil
        ))
        translationTask = Task { [weak self, translationService] in
            guard !Task.isCancelled else { return }
            let output: String
            do {
                output = try await translationService.translate(next.text)
            } catch is CancellationError {
                return
            } catch {
                output = "⚠️ \(error.localizedDescription)"
            }
            guard let self, self.isActive, !Task.isCancelled else { return }
            self.onShowOverlay?(next.at, TranslationResult(
                originalText: next.text, translatedText: output, isLoading: false, isSelection: next.wordBounds == nil
            ))
        }
    }

    private func speakIfRequested(_ text: String) {
        guard isOptionHeld, !text.isEmpty, text != lastSpokenText else { return }
        lastSpokenText = text
        if speechSynth == nil { speechSynth = AVSpeechSynthesizer() }
        speechSynth?.stopSpeaking(at: .immediate)
        let utterance = AVSpeechUtterance(string: text)
        if let language = NSLinguisticTagger.dominantLanguage(for: text) {
            utterance.voice = AVSpeechSynthesisVoice(language: language)
        }
        speechSynth?.speak(utterance)
    }
}

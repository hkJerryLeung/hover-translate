import Foundation
import AppKit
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
                cancelCapture()
                if reading?.wordBounds != nil { clearReading() }
            }
        }
    }
    @Published var targetLanguageCode: String {
        didSet {
            guard targetLanguageCode != oldValue else { return }
            defaults.set(targetLanguageCode, forKey: "targetLanguage")
            translationService.setTargetLanguage(code: targetLanguageCode)
            if inputReady(), let reading { translate(reading) }
        }
    }

    var onShowOverlay: ((CGPoint, TranslationResult) -> Void)?
    var onHideOverlay: (() -> Void)?

    private let defaults: UserDefaults
    private let input: CaptureInput
    private var didRequestPermissions = false
    var interactingWithOverlay: () -> Bool = { false }
    private let hotkeyManager = HotkeyManager()
    private let translationService: TranslationService
    private let pronunciation: Pronunciation
    private var quietUntil: ContinuousClock.Instant?
    private var isOptionHeld = false
    private var lastSpokenText = ""

    private var pollTimer: Timer?
    private var selectionTask: Task<Void, Never>?
    private var recognitionTask: Task<Void, Never>?
    private var candidate: (word: HoverWord, point: CGPoint)?
    private var forcePending = false
    private var translationTask: Task<Void, Never>?
    private var reading: Reading?
    private var showingSizeWarning = false
    private var lastCaptureLocation: CGPoint?

    private let minMouseMovement: CGFloat = 15
    private let wordLeaveMargin: CGFloat = 8

    init(
        defaults: UserDefaults = .standard,
        service: TranslationService? = nil,
        input: CaptureInput? = nil,
        pronunciation: Pronunciation? = nil
    ) {
        self.defaults = defaults
        capturePreferences = CapturePreferences(defaults: defaults)
        translationService = service ?? TranslationService()
        self.input = input ?? .live()
        self.pronunciation = pronunciation ?? .live()
        targetLanguageCode = defaults.string(forKey: "targetLanguage") ?? "zh-Hant"
        isEnabled = defaults.object(forKey: "isEnabled") as? Bool ?? true
        translationService.setTargetLanguage(code: targetLanguageCode)
    }

    func start() {
        hotkeyManager.onOptionKeyDown = { [weak self] in self?.beginPronunciation() }
        hotkeyManager.onOptionKeyUp = { [weak self] in self?.endPronunciation() }
        hotkeyManager.onScroll = { [weak self] in self?.inputChanged(.scroll) }
        hotkeyManager.onClick = { [weak self] in self?.inputChanged(.click) }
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
        if !didRequestPermissions {
            didRequestPermissions = true
            input.requestPermissions()
        }
        guard isEnabled else { return }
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
        cancelCapture()
        input.resetContent()
        clearReading()
        translationService.clearCache()
        quietUntil = nil
        hotkeyManager.cancelPronunciation()
        endPronunciation()
    }

    enum InputChange { case scroll, click, displayOrApp }

    func inputChanged(_ change: InputChange) {
        guard isActive else { return }
        // Let a selected passage stay readable while scrolling, but refresh a
        // hover after the text underneath a stationary pointer has changed.
        if change == .scroll, let reading, reading.wordBounds == nil { return }
        if change == .displayOrApp {
            input.resetContent()
            hotkeyManager.cancelPronunciation()
            endPronunciation()
        }
        cancelCapture()
        clearReading()
        // Reuse the existing timer. A scroll burst does not create a task per event.
        quietUntil = .now + .milliseconds(160)
    }

    private func cancelCapture() {
        selectionTask?.cancel()
        selectionTask = nil
        cancelRecognition()
    }

    private func cancelRecognition() {
        recognitionTask?.cancel()
        recognitionTask = nil
        candidate = nil
        lastCaptureLocation = nil
        forcePending = false
    }

    private func clearReading() {
        stopSpeaking()
        translationTask?.cancel()
        translationTask = nil
        lastCaptureLocation = nil
        if reading != nil || showingSizeWarning { onHideOverlay?() }
        showingSizeWarning = false
        reading = nil
    }

    /// Check again across every suspension. A protected field or a drag must
    /// also invalidate OCR and pending network responses from the previous state.
    private func inputReady() -> Bool {
        guard isActive, !Task.isCancelled else { return false }
        if input.secureInput() || (input.dragging() && !interactingWithOverlay()) {
            cancelCapture()
            clearReading()
            endPronunciation()
            return false
        }
        return true
    }

    func requestCapture(force: Bool = false) {
        guard inputReady() else { return }
        if let quietUntil, ContinuousClock.now < quietUntil { return }
        if force { forcePending = true }
        guard selectionTask == nil else { return }
        selectionTask = Task { [weak self] in
            guard let self, self.inputReady() else { return }
            // Check a fresh selection after OCR, even if the result arrives
            // while a previous Accessibility lookup is still in progress.
            let ready = self.candidate
            self.candidate = nil
            let selection = await self.input.selection()
            guard self.inputReady() else { return }
            self.selectionTask = nil
            if selection != .empty {
                self.cancelRecognition()
                self.handleSelection(selection)
            } else if self.candidate != nil {
                self.requestCapture()
            } else {
                self.handleHover(ready)
            }
        }
    }

    private func handleSelection(_ selection: Selection) {
        if showingSizeWarning && selection != .tooLong { clearReading() }
        switch selection {
        case .tooLong:
            endPronunciation()
            if !showingSizeWarning {
                clearReading()
                showingSizeWarning = true
                onShowOverlay?(input.mouseLocation(), TranslationResult(
                    originalText: "未送出文字", translatedText: TranslationError.selectionTooLong.localizedDescription,
                    isLoading: false
                ))
            }
        case .protected:
            endPronunciation()
            clearReading()
        case .text(let text):
            if reading?.wordBounds != nil || reading?.text != text {
                translate(Reading(text: text, at: input.mouseLocation(), wordBounds: nil))
            }
            speakIfRequested(text)
        case .empty:
            break
        }
    }

    private func handleHover(_ ready: (word: HoverWord, point: CGPoint)?) {
        if showingSizeWarning { clearReading() }
        let point = input.mouseLocation()
        if let reading {
            if let bounds = reading.wordBounds, isNear(point, bounds) {
                forcePending = false
                speakIfRequested(reading.text)
                return
            }
            clearReading()
        }
        if let ready, isNear(point, ready.word.bounds) {
            forcePending = false
            translate(Reading(text: ready.word.text, at: ready.point, wordBounds: ready.word.bounds))
            speakIfRequested(ready.word.text)
            return
        }
        guard recognitionTask == nil else { return }
        if !forcePending, let last = lastCaptureLocation,
           hypot(point.x - last.x, point.y - last.y) < minMouseMovement { return }

        lastCaptureLocation = point
        forcePending = false
        let size = capturePreferences.size
        // Model loading and Vision can be slow. Keep selection polling available
        // and allow at most one outstanding hover for this capture context.
        recognitionTask = Task { [weak self, input] in
            guard !Task.isCancelled else { return }
            let allowed = await input.permitsHover(point)
            guard self?.inputReady() == true else { return }
            let word = allowed ? try? await input.wordAt(point, size) : nil
            guard let self, self.inputReady() else { return }
            self.recognitionTask = nil
            if let word, word.text.count >= 2, self.isNear(point, word.bounds),
               self.isNear(input.mouseLocation(), word.bounds) {
                self.candidate = (word, point)
            }
            if self.candidate != nil || self.forcePending { self.requestCapture() }
        }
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
            guard self?.inputReady() == true else { return }
            let output: String
            do {
                output = try await translationService.translate(next.text)
            } catch is CancellationError {
                return
            } catch {
                output = "⚠️ \(error.localizedDescription)"
            }
            guard let self, self.inputReady() else { return }
            self.onShowOverlay?(next.at, TranslationResult(
                originalText: next.text, translatedText: output, isLoading: false, isSelection: next.wordBounds == nil
            ))
        }
    }

    func beginPronunciation() {
        guard inputReady(), !isOptionHeld else { return }
        isOptionHeld = true
        requestCapture(force: true)
    }

    func endPronunciation() {
        isOptionHeld = false
        forcePending = false
        stopSpeaking()
    }

    private func stopSpeaking() {
        guard !lastSpokenText.isEmpty else { return }
        lastSpokenText = ""
        pronunciation.stop()
    }

    private func speakIfRequested(_ text: String) {
        guard isOptionHeld, !text.isEmpty, text != lastSpokenText else { return }
        stopSpeaking()
        lastSpokenText = text
        pronunciation.speak(text)
    }
}

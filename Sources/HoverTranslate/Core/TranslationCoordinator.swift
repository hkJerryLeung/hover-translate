import Foundation
import AppKit
import AVFoundation
import Combine

/// Result of a translation operation
struct TranslationResult {
    let originalText: String
    let translatedText: String
    let isLoading: Bool
}

/// Coordinates the entire translation pipeline
@MainActor
class TranslationCoordinator: ObservableObject {
    // MARK: - Published state
    @Published var isEnabled: Bool = true {
        didSet { UserDefaults.standard.set(isEnabled, forKey: "isEnabled") }
    }
    @Published var isActive: Bool = false
    @Published var targetLanguageCode: String = "zh-Hant" {
        didSet {
            UserDefaults.standard.set(targetLanguageCode, forKey: "targetLanguage")
            translationService.setTargetLanguage(code: targetLanguageCode)
        }
    }
    
    // MARK: - Callbacks
    var onShowOverlay: ((CGPoint, TranslationResult) -> Void)?
    var onHideOverlay: (() -> Void)?
    
    // MARK: - Core components
    private let mouseTracker = MouseTracker()
    let screenCapture = ScreenCapture()
    private let textRecognizer = TextRecognizer()
    let translationService = TranslationService()
    private let hotkeyManager = HotkeyManager()
    private let selectionDetector = SelectionDetector()
    
    // MARK: - TTS
    private let speechSynth = AVSpeechSynthesizer()
    private var isOptionHeld = false
    private var lastSpokenText: String = ""
    
    // MARK: - Internal state
    private var pollTimer: Timer?
    private var lastRecognizedText: String = ""
    private var isProcessing = false
    private var lastCaptureLocation: CGPoint = .zero
    private var currentWordScreenRect: CGRect = .zero
    private var isShowingTranslation = false
    
    // MARK: - Configuration
    var pollInterval: TimeInterval = 0.2
    var minMouseMovement: CGFloat = 15.0
    var wordLeaveMargin: CGFloat = 8.0
    
    init() {
        if let savedLang = UserDefaults.standard.string(forKey: "targetLanguage") {
            targetLanguageCode = savedLang
            translationService.setTargetLanguage(code: savedLang)
        }
        isEnabled = UserDefaults.standard.object(forKey: "isEnabled") as? Bool ?? true
    }
    
    // MARK: - Lifecycle
    
    func start() {
        mouseTracker.start()
        
        if !screenCapture.checkPermission() {
            print("⚠️ Screen recording permission not granted!")
            screenCapture.requestPermission()
        } else {
            print("✅ Screen recording permission granted")
        }
        
        // Check accessibility permission for selected text
        if !selectionDetector.checkPermission() {
            print("⚠️ Accessibility permission not granted — selected text detection won't work")
            print("   → System Settings → Privacy & Security → Accessibility")
            selectionDetector.requestPermission()
        } else {
            print("✅ Accessibility permission granted")
        }
        
        // Option key = speak text
        hotkeyManager.onOptionKeyDown = { [weak self] in
            guard let self = self, self.isActive else { return }
            self.isOptionHeld = true
            self.lastSpokenText = ""
            // Check for selected text first, then OCR
            Task { await self.performCapture(speakResult: true) }
        }
        hotkeyManager.onOptionKeyUp = { [weak self] in
            self?.isOptionHeld = false
            self?.speechSynth.stopSpeaking(at: .immediate)
        }
        
        // ⌘⌥T = toggle translation
        hotkeyManager.onToggle = { [weak self] in
            self?.toggle()
        }
        
        hotkeyManager.startListening()
    }
    
    func stop() {
        deactivate()
        hotkeyManager.stopListening()
        mouseTracker.stop()
    }
    
    // MARK: - Toggle
    
    func toggle() {
        if isActive { deactivate() } else { activate() }
    }
    
    func activate() {
        guard isEnabled else { return }
        isActive = true
        lastRecognizedText = ""
        lastCaptureLocation = .zero
        currentWordScreenRect = .zero
        isShowingTranslation = false
        print("▶️ Translation ON (⌘⌥T to toggle)")
        
        Task { await performCapture() }
        pollTimer?.invalidate()
        pollTimer = Timer.scheduledTimer(withTimeInterval: pollInterval, repeats: true) { [weak self] _ in
            Task { await self?.checkMouseAndCapture() }
        }
    }
    
    func deactivate() {
        pollTimer?.invalidate()
        pollTimer = nil
        lastRecognizedText = ""
        isActive = false
        isShowingTranslation = false
        currentWordScreenRect = .zero
        onHideOverlay?()
        speechSynth.stopSpeaking(at: .immediate)
        print("⏸️ Translation OFF")
    }
    
    // MARK: - Mouse check + auto-hide
    
    private func checkMouseAndCapture() async {
        guard isActive else { return }
        let mouseLocation = await MainActor.run { mouseTracker.currentLocation }
        
        if isShowingTranslation && currentWordScreenRect != .zero {
            let expandedRect = currentWordScreenRect.insetBy(dx: -wordLeaveMargin, dy: -wordLeaveMargin)
            if !expandedRect.contains(mouseLocation) {
                await MainActor.run {
                    onHideOverlay?()
                    isShowingTranslation = false
                    currentWordScreenRect = .zero
                    lastRecognizedText = ""
                    lastCaptureLocation = .zero
                }
                await performCapture()
                return
            } else {
                return
            }
        }
        await performCapture()
    }
    
    // MARK: - TTS
    
    private func speak(_ text: String) {
        guard !text.isEmpty, text != lastSpokenText else { return }
        lastSpokenText = text
        speechSynth.stopSpeaking(at: .immediate)
        let utterance = AVSpeechUtterance(string: text)
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate
        utterance.volume = 1.0
        if let lang = NSLinguisticTagger.dominantLanguage(for: text) {
            utterance.voice = AVSpeechSynthesisVoice(language: lang)
        }
        speechSynth.speak(utterance)
        print("🔊 \"\(text)\"")
    }
    
    // MARK: - Capture pipeline
    
    private func performCapture(speakResult: Bool = false) async {
        guard isActive, !isProcessing else { return }
        isProcessing = true
        
        let mouseLocation = await MainActor.run { mouseTracker.currentLocation }
        
        // *** Priority 1: Check for selected text (for phrasal verbs / sentences) ***
        if let selectedText = await selectionDetector.getSelectedText(), selectedText.count >= 2 {
            // Has selected text — translate the entire selection
            if speakResult || isOptionHeld {
                speak(selectedText)
            }
            
            if selectedText != lastRecognizedText {
                lastRecognizedText = selectedText
                print("📋 Selected: \"\(selectedText)\"")
                
                await MainActor.run {
                    isShowingTranslation = true
                    currentWordScreenRect = .zero  // Don't auto-hide for selections
                    onShowOverlay?(mouseLocation, TranslationResult(
                        originalText: selectedText,
                        translatedText: "翻譯中...",
                        isLoading: true
                    ))
                }
                
                do {
                    let translated = try await translationService.translate(selectedText)
                    print("✅ \"\(selectedText)\" → \"\(translated)\"")
                    await MainActor.run {
                        guard isActive else { return }
                        onShowOverlay?(mouseLocation, TranslationResult(
                            originalText: selectedText,
                            translatedText: translated,
                            isLoading: false
                        ))
                    }
                } catch {
                    print("⚠️ Translation error: \(error)")
                    await MainActor.run {
                        onShowOverlay?(mouseLocation, TranslationResult(
                            originalText: selectedText,
                            translatedText: "⚠️ \(error.localizedDescription)",
                            isLoading: false
                        ))
                    }
                }
            }
            isProcessing = false
            return
        }
        
        // *** Priority 2: OCR single word under cursor ***
        if !speakResult {
            let distance = hypot(mouseLocation.x - lastCaptureLocation.x, mouseLocation.y - lastCaptureLocation.y)
            if lastCaptureLocation != .zero && distance < minMouseMovement {
                isProcessing = false
                return
            }
        }
        lastCaptureLocation = mouseLocation
        
        guard let image = await screenCapture.capture(around: mouseLocation) else {
            isProcessing = false
            return
        }
        
        do {
            let words = try await textRecognizer.recognizeWords(in: image)
            guard !words.isEmpty,
                  let closest = textRecognizer.findWordClosestToCenter(words) else {
                isProcessing = false
                return
            }
            
            let recognizedText = closest.word.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !recognizedText.isEmpty, recognizedText.count >= 2 else {
                isProcessing = false
                return
            }
            
            if speakResult || isOptionHeld { speak(recognizedText) }
            
            if recognizedText == lastRecognizedText {
                isProcessing = false
                return
            }
            
            lastRecognizedText = recognizedText
            
            let captureSize = screenCapture.captureSize
            let wordBox = closest.boundingBox
            currentWordScreenRect = CGRect(
                x: mouseLocation.x - captureSize.width/2 + wordBox.minX * captureSize.width,
                y: mouseLocation.y - captureSize.height/2 + wordBox.minY * captureSize.height,
                width: wordBox.width * captureSize.width,
                height: wordBox.height * captureSize.height
            )
            
            print("🔍 \"\(recognizedText)\"")
            
            await MainActor.run {
                isShowingTranslation = true
                onShowOverlay?(mouseLocation, TranslationResult(
                    originalText: recognizedText,
                    translatedText: "翻譯中...",
                    isLoading: true
                ))
            }
            
            do {
                let translated = try await translationService.translate(recognizedText)
                print("✅ \"\(recognizedText)\" → \"\(translated)\"")
                await MainActor.run {
                    guard isActive else { return }
                    onShowOverlay?(mouseLocation, TranslationResult(
                        originalText: recognizedText,
                        translatedText: translated,
                        isLoading: false
                    ))
                }
            } catch {
                print("⚠️ Translation error: \(error)")
                await MainActor.run {
                    onShowOverlay?(mouseLocation, TranslationResult(
                        originalText: recognizedText,
                        translatedText: "⚠️ \(error.localizedDescription)",
                        isLoading: false
                    ))
                }
            }
        } catch {
            print("⚠️ Pipeline error: \(error)")
        }
        
        isProcessing = false
    }
}

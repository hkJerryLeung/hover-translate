import AppKit
import Carbon.HIToolbox

/// Keep live permissions, pointer state and capture separate from scheduling.
@MainActor
struct CaptureInput {
    var selection: () async -> Selection
    var wordAt: (CGPoint, CGSize) async throws -> TranslationCoordinator.HoverWord?
    var mouseLocation: () -> CGPoint
    var secureInput: () -> Bool = { false }
    var dragging: () -> Bool = { false }
    var permitsHover: (CGPoint) async -> Bool = { _ in true }
    var requestPermissions: () -> Void = {}
    var resetContent: () -> Void = {}

    static func live() -> Self {
        let screen = ScreenCapture()
        let detector = SelectionDetector()
        let tracker = MouseTracker()
        let recognizer = TextRecognizer()
        return CaptureInput(
            selection: { await detector.selection() },
            wordAt: { point, size in
                guard let capture = try await screen.capture(around: point, size: size) else { return nil }
                let words = try await recognizer.recognizeWords(in: capture.image)
                guard let closest = capture.region.closestWord(in: words) else { return nil }
                return .init(text: closest.word, bounds: capture.region.globalRect(closest.boundingBox))
            },
            mouseLocation: { tracker.currentLocation },
            secureInput: { IsSecureEventInputEnabled() },
            dragging: { NSEvent.pressedMouseButtons & 1 != 0 },
            permitsHover: { await detector.permitsHover(at: $0) },
            requestPermissions: {
                if !screen.checkPermission() { screen.requestPermission() }
                detector.requestPermissionIfNeeded()
            },
            resetContent: { screen.reset() }
        )
    }
}

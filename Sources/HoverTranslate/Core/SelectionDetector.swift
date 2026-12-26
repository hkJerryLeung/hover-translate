import AppKit
import Carbon.HIToolbox

/// A protected field must suppress OCR as well as selection translation.
enum Selection: Equatable {
    case empty
    case text(String)
    case protected
    case tooLong

    init(_ raw: String?) {
        guard let raw else { self = .empty; return }
        guard raw.utf8.count <= TranslationRequests.selectionByteLimit else { self = .tooLong; return }
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.count >= 2 else { self = .empty; return }
        self = .text(text)
    }
}

/// Synchronous Accessibility IPC runs outside the main actor. No clipboard fallback.
struct SelectionDetector {
    func selection() async -> Selection {
        guard !Task.isCancelled, !IsSecureEventInputEnabled() else { return .protected }
        guard AXIsProcessTrusted() else { return .empty }
        let system = AXUIElementCreateSystemWide()
        do {
            guard let app = try element(system, kAXFocusedApplicationAttribute),
                  let focused = try element(app, kAXFocusedUIElementAttribute) else { return .empty }
            let subrole = try attribute(focused, kAXSubroleAttribute) as? String
            return try Self.selection(subrole: subrole) {
                guard !IsSecureEventInputEnabled() else { throw CancellationError() }
                return try attribute(focused, kAXSelectedTextAttribute) as? String
            }
        } catch {
            // An unresponsive or obsolete element is not evidence of an empty selection.
            return .protected
        }
    }

    static func selection(subrole: String?, read: () throws -> String?) rethrows -> Selection {
        guard subrole != kAXSecureTextFieldSubrole as String else { return .protected }
        return try Selection(read())
    }

    static func topLeftPoint(_ point: CGPoint, primaryHeight: CGFloat) -> CGPoint {
        CGPoint(x: point.x, y: primaryHeight - point.y)
    }

    /// Also check an unfocused password field under the pointer. This lookup is
    /// only needed immediately before OCR, never during a steady hover.
    func permitsHover(at point: CGPoint) async -> Bool {
        guard !Task.isCancelled, !IsSecureEventInputEnabled() else { return false }
        guard AXIsProcessTrusted() else { return true }
        let position = Self.topLeftPoint(point, primaryHeight: CGDisplayBounds(CGMainDisplayID()).height)
        var target: AXUIElement?
        let status = AXUIElementCopyElementAtPosition(
            AXUIElementCreateSystemWide(), Float(position.x), Float(position.y), &target
        )
        if status == .noValue || status == .notImplemented { return true }
        guard status == .success, let target else { return false }
        do {
            let subrole = try attribute(target, kAXSubroleAttribute) as? String
            return subrole != kAXSecureTextFieldSubrole as String
        } catch {
            return false
        }
    }

    private func attribute(_ parent: AXUIElement, _ name: String) throws -> CFTypeRef? {
        try Task.checkCancellation()
        var value: CFTypeRef?
        switch AXUIElementCopyAttributeValue(parent, name as CFString, &value) {
        case .success: return value
        case .attributeUnsupported, .noValue, .notImplemented: return nil
        default: throw CancellationError()
        }
    }

    private func element(_ parent: AXUIElement, _ name: String) throws -> AXUIElement? {
        guard let value = try attribute(parent, name) else { return nil }
        guard CFGetTypeID(value) == AXUIElementGetTypeID() else { throw CancellationError() }
        return (value as! AXUIElement)
    }

    @MainActor
    func requestPermissionIfNeeded() {
        guard !AXIsProcessTrusted() else { return }
        // kAXTrustedCheckOptionPrompt is imported as mutable C storage.
        // Use its immutable option key on the main actor.
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        AXIsProcessTrustedWithOptions(options)
    }
}

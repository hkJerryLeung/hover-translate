import AppKit

/// Read the pointer on demand without a global event tap.
@MainActor
struct MouseTracker {
    var currentLocation: CGPoint { NSEvent.mouseLocation }
}

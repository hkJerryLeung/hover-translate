import Foundation
import AppKit
import CoreGraphics

/// Tracks the global mouse position using CGEvent taps
class MouseTracker {
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    
    /// Current mouse location in screen coordinates
    var currentLocation: CGPoint {
        NSEvent.mouseLocation
    }
    
    /// Start tracking mouse events
    func start() {
        // We don't actually need a CGEvent tap just for position -
        // NSEvent.mouseLocation gives us the current position on demand.
        // CGEvent tap would be needed if we wanted callbacks on every move,
        // but since we poll on-demand when Option is held, this is simpler.
    }
    
    func stop() {
        if let eventTap = eventTap {
            CGEvent.tapEnable(tap: eventTap, enable: false)
            self.eventTap = nil
        }
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetCurrent(), source, .commonModes)
            self.runLoopSource = nil
        }
    }
    
    deinit {
        stop()
    }
}

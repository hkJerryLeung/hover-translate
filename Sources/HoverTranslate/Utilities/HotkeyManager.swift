import AppKit

/// Manages hotkeys: Option for TTS, ⌘⌥T for toggle
class HotkeyManager {
    /// Called when Option key is pressed/released
    var onOptionKeyDown: (() -> Void)?
    var onOptionKeyUp: (() -> Void)?
    /// Called when ⌘⌥T is pressed
    var onToggle: (() -> Void)?
    
    private var globalFlagsMonitor: Any?
    private var localFlagsMonitor: Any?
    private var globalKeyMonitor: Any?
    private var localKeyMonitor: Any?
    private var isOptionHeld = false
    
    func startListening() {
        // Option key detection (flags)
        globalFlagsMonitor = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            self?.handleFlags(event)
        }
        localFlagsMonitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            self?.handleFlags(event)
            return event
        }
        
        // ⌘⌥T shortcut detection (keyDown)
        globalKeyMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            self?.handleKeyDown(event)
        }
        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            // Do not route the same shortcut to the SwiftUI menu a second time.
            self?.handleKeyDown(event) == true ? nil : event
        }
    }
    
    private func handleFlags(_ event: NSEvent) {
        let optionPressed = event.modifierFlags.contains(.option)
            && event.modifierFlags.intersection([.command, .control]).isEmpty
        if optionPressed && !isOptionHeld {
            isOptionHeld = true
            onOptionKeyDown?()
        } else if !optionPressed && isOptionHeld {
            isOptionHeld = false
            onOptionKeyUp?()
        }
    }
    
    @discardableResult
    private func handleKeyDown(_ event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags.intersection([.command, .option, .shift, .control])
        guard modifiers == [.command, .option], event.keyCode == 17 else { return false }
        if !event.isARepeat { onToggle?() }
        return true
    }
    
    func stopListening() {
        if let m = globalFlagsMonitor { NSEvent.removeMonitor(m); globalFlagsMonitor = nil }
        if let m = localFlagsMonitor { NSEvent.removeMonitor(m); localFlagsMonitor = nil }
        if let m = globalKeyMonitor { NSEvent.removeMonitor(m); globalKeyMonitor = nil }
        if let m = localKeyMonitor { NSEvent.removeMonitor(m); localKeyMonitor = nil }
        isOptionHeld = false
    }
    
    deinit { stopListening() }
}

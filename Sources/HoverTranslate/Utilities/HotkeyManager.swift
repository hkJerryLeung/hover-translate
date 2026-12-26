import AppKit

/// Only a deliberate hold of Option by itself starts speech. No typed characters
/// are read or stored. AppKit dispatches local and global monitors on the main thread.
@MainActor
final class HotkeyManager {
    var onOptionKeyDown: (() -> Void)?
    var onOptionKeyUp: (() -> Void)?
    var onToggle: (() -> Void)?
    var onScroll: (() -> Void)?
    var onClick: (() -> Void)?

    // Scope AppKit tokens to a single listening session. The holder also
    // removes them if the owner goes away before the normal stop callback.
    private final class Monitors {
        var global: Any?
        var local: Any?
        deinit {
            if let global { NSEvent.removeMonitor(global) }
            if let local { NSEvent.removeMonitor(local) }
        }
    }
    private var monitors: Monitors?
    private enum OptionState { case idle, pending, speaking, chord }
    private var option: OptionState = .idle
    private var pending: Task<Void, Never>?

    func startListening() {
        guard monitors == nil else { return }
        let installed = Monitors()
        let mask: NSEvent.EventTypeMask = [.flagsChanged, .keyDown, .leftMouseDown, .scrollWheel]
        installed.global = NSEvent.addGlobalMonitorForEvents(matching: mask) { [weak self] event in
            _ = self?.handle(event)
        }
        installed.local = NSEvent.addLocalMonitorForEvents(matching: mask) { [weak self] event in
            // Scrolling or selecting inside the translation must leave the source intact.
            if (event.type == .scrollWheel || event.type == .leftMouseDown) && event.window is OverlayPanel {
                return event
            }
            // Avoid routing the shortcut to the SwiftUI menu a second time.
            return self?.handle(event) == true ? nil : event
        }
        monitors = installed
    }

    private func handle(_ event: NSEvent) -> Bool {
        switch event.type {
        case .flagsChanged: handleFlags(event)
        case .keyDown: return handleKeyDown(event)
        case .scrollWheel: onScroll?()
        case .leftMouseDown: onClick?()
        default: break
        }
        return false
    }

    func handleFlags(_ event: NSEvent) {
        let flags = event.modifierFlags
        guard flags.contains(.option) else { finishOption(next: .idle); return }
        guard flags.intersection([.command, .control, .shift, .function]).isEmpty else {
            finishOption(next: .chord)
            return
        }
        // Releasing Command first in ⌘⌥T must not start reading the new selection.
        guard option == .idle else { return }
        option = .pending
        pending = Task { @MainActor [weak self] in
            do { try await Task.sleep(for: .milliseconds(160)) } catch { return }
            guard let self, !Task.isCancelled, self.option == .pending else { return }
            self.pending = nil
            self.option = .speaking
            self.onOptionKeyDown?()
        }
    }

    func handleKeyDown(_ event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags.intersection([.command, .option, .shift, .control, .function])
        if modifiers.contains(.option) { finishOption(next: .chord) }
        guard modifiers == [.command, .option], event.keyCode == 17 else { return false }
        if !event.isARepeat { onToggle?() }
        return true
    }

    private func finishOption(next: OptionState) {
        pending?.cancel()
        pending = nil
        let wasSpeaking = option == .speaking
        option = next
        if wasSpeaking { onOptionKeyUp?() }
    }

    func cancelPronunciation() {
        if option != .idle { finishOption(next: .chord) }
    }

    func stopListening() {
        monitors = nil
        finishOption(next: .idle)
    }
}

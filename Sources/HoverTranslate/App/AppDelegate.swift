import AppKit
import SwiftUI
import Combine

@MainActor
class AppDelegate: NSObject, NSApplicationDelegate {
    let translationCoordinator = TranslationCoordinator()
    private var overlayPanel: OverlayPanel?
    
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Create overlay panel
        overlayPanel = OverlayPanel()
        
        translationCoordinator.onShowOverlay = { [weak self] point, result in
            self?.overlayPanel?.showNear(point: point, result: result)
        }
        translationCoordinator.onHideOverlay = { [weak self] in
            self?.overlayPanel?.hideOverlay()
        }
        translationCoordinator.interactingWithOverlay = { [weak self] in
            guard let panel = self?.overlayPanel, panel.isVisible, !panel.ignoresMouseEvents else { return false }
            return panel.frame.contains(NSEvent.mouseLocation)
        }
        translationCoordinator.start()
        translationCoordinator.activate()
        
        print("✅ HoverTranslate is running. Use menu bar icon to toggle translation. Hold ⌥ Option to hear pronunciation.")
    }
    
    func applicationWillTerminate(_ notification: Notification) {
        translationCoordinator.stop()
    }
}

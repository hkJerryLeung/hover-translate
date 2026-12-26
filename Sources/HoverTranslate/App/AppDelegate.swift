import AppKit
import SwiftUI
import Combine

@MainActor
class AppDelegate: NSObject, NSApplicationDelegate {
    let translationCoordinator = TranslationCoordinator()
    private var overlayPanel: OverlayPanel?
    
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Create overlay panel
        overlayPanel = OverlayPanel(coordinator: translationCoordinator)
        
        // Set up callbacks
        translationCoordinator.onShowOverlay = { [weak self] point, result in
            DispatchQueue.main.async {
                self?.overlayPanel?.showNear(point: point, result: result)
            }
        }
        translationCoordinator.onHideOverlay = { [weak self] in
            DispatchQueue.main.async {
                self?.overlayPanel?.hideOverlay()
            }
        }
        
        // Start listening
        translationCoordinator.start()
        
        // Auto-activate so menu bar icon shows (syncs with Control Center toggle)
        translationCoordinator.activate()
        
        print("✅ HoverTranslate is running. Use menu bar icon to toggle translation. Hold ⌥ Option to hear pronunciation.")
    }
    
    func applicationWillTerminate(_ notification: Notification) {
        translationCoordinator.stop()
    }
}

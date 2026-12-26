import AppKit
import SwiftUI

/// A floating, non-activating panel that displays translation results near the cursor
class OverlayPanel: NSPanel {
    private var shouldShowOverlay = false
    private var contentHostingView: NSHostingView<OverlayContentView>?
    private var contentViewModel = OverlayContentViewModel()
    
    init(coordinator: TranslationCoordinator) {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 300, height: 80),
            styleMask: [.nonactivatingPanel, .borderless],
            backing: .buffered,
            defer: true
        )
        
        self.level = .floating
        self.isOpaque = false
        self.backgroundColor = .clear
        self.hasShadow = true
        self.isMovableByWindowBackground = false
        self.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        self.hidesOnDeactivate = false
        self.animationBehavior = .utilityWindow
        
        let contentView = OverlayContentView(viewModel: contentViewModel)
        let hostingView = NSHostingView(rootView: contentView)
        hostingView.frame = self.contentRect(forFrameRect: self.frame)
        self.contentView = hostingView
        self.contentHostingView = hostingView
    }
    
    /// Show the panel near cursor — positioned directly at top-right of mouse
    func showNear(point: CGPoint, result: TranslationResult) {
        contentViewModel.originalText = result.originalText
        contentViewModel.translatedText = result.translatedText
        contentViewModel.isLoading = result.isLoading
        
        let panelWidth: CGFloat = 280
        let panelHeight: CGFloat = 70
        
        // Position: directly to the top-right of cursor, very close
        let offsetX: CGFloat = 12
        let offsetY: CGFloat = 8
        
        var panelX = point.x + offsetX
        var panelY = point.y + offsetY
        
        // Find the screen containing the mouse
        var screenFrame = NSScreen.main?.visibleFrame ?? .zero
        for screen in NSScreen.screens {
            if screen.frame.contains(point) {
                screenFrame = screen.visibleFrame
                break
            }
        }
        
        // If goes off right edge, flip to left
        if panelX + panelWidth > screenFrame.maxX {
            panelX = point.x - panelWidth - offsetX
        }
        // If goes off top, flip below
        if panelY + panelHeight > screenFrame.maxY {
            panelY = point.y - panelHeight - offsetY
        }
        // Clamp to screen
        panelX = max(screenFrame.minX, panelX)
        panelY = max(screenFrame.minY, panelY)
        
        let panelFrame = NSRect(x: panelX, y: panelY, width: panelWidth, height: panelHeight)
        self.setFrame(panelFrame, display: true)
        
        let needsFadeIn = !isVisible || !shouldShowOverlay
        shouldShowOverlay = true
        if needsFadeIn {
            self.alphaValue = 0
            self.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { context in
                context.duration = WWT.fadeInDuration
                self.animator().alphaValue = 1.0
            }
        }
    }
    
    /// Hide the overlay
    func hideOverlay() {
        guard isVisible, shouldShowOverlay else { return }
        shouldShowOverlay = false
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = WWT.leaveDuration
            self.animator().alphaValue = 0
        }, completionHandler: {
            if !self.shouldShowOverlay { self.orderOut(nil) }
        })
    }
}

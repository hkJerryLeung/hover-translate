import AppKit
import SwiftUI

/// A non-activating result panel. It never reads or changes the user's selection.
class OverlayPanel: NSPanel {
    private let host = NSHostingController(rootView: OverlayContentView(result: nil))
    var displayedResult: TranslationResult? { host.rootView.result }

    init() {
        super.init(contentRect: .zero, styleMask: [.nonactivatingPanel, .borderless],
                   backing: .buffered, defer: true)
        level = .floating
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        isMovableByWindowBackground = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        hidesOnDeactivate = false
        animationBehavior = .none
        host.sizingOptions = []
        contentView = host.view
    }

    func showNear(point: CGPoint, result: TranslationResult) {
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(point) }),
              let placement = OverlayPlacement(near: point, visibleFrame: screen.visibleFrame) else {
            hideOverlay()
            return
        }

        // Measure the actual SwiftUI text, including the user's font metrics.
        // Do not retain a second view or a second copy of a previous selection.
        host.rootView = OverlayContentView(result: result)
        let size = host.sizeThatFits(in: CGSize(width: placement.maxWidth, height: .greatestFiniteMagnitude))
        var next = placement.frame(fitting: size)
        if size.height > next.height {
            // Leave room for the scroll indicator without wrapping a line twice.
            next = placement.frame(fitting: CGSize(width: placement.maxWidth, height: size.height))
            host.rootView = OverlayContentView(result: result, scrolls: true)
        }
        ignoresMouseEvents = !result.isSelection
        setFrame(next, display: true)
        if !isVisible { orderFrontRegardless() }
    }

    func hideOverlay() {
        // A pending fade-out must never hide the next word or retain the old one.
        orderOut(nil)
        host.rootView = OverlayContentView(result: nil)
    }
}

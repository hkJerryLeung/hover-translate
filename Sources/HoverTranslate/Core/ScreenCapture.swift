import Foundation
import AppKit
import ScreenCaptureKit
import CoreGraphics

/// Captures a region of the screen around the mouse cursor using ScreenCaptureKit
class ScreenCapture {
    
    /// Size of the capture region in points
    var captureSize = CGSize(width: 400, height: 120)
    
    /// Cached shareable content
    private var cachedContent: SCShareableContent?
    private var lastContentFetch: Date = .distantPast
    private let contentCacheDuration: TimeInterval = 10.0
    
    /// Check if we have screen recording permission
    func checkPermission() -> Bool {
        return CGPreflightScreenCaptureAccess()
    }
    
    /// Request screen recording permission
    func requestPermission() {
        CGRequestScreenCaptureAccess()
    }
    
    /// Get or refresh the shareable content
    private func getContent() async throws -> SCShareableContent {
        let now = Date()
        if let cached = cachedContent, now.timeIntervalSince(lastContentFetch) < contentCacheDuration {
            return cached
        }
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        cachedContent = content
        lastContentFetch = now
        
        // Debug: print display info once
        for (i, d) in content.displays.enumerated() {
            print("🖥️ Display[\(i)]: id=\(d.displayID) \(d.width)x\(d.height)")
        }
        for screen in NSScreen.screens {
            let sid = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID ?? 0
            print("🖥️ NSScreen: id=\(sid) frame=\(screen.frame)")
        }
        
        return content
    }
    
    /// Find the NSScreen containing the point (AppKit coordinates)
    private func findScreen(for point: CGPoint) -> NSScreen? {
        for screen in NSScreen.screens {
            if screen.frame.contains(point) {
                return screen
            }
        }
        return NSScreen.main
    }
    
    /// Find the SCDisplay matching an NSScreen
    private func findDisplay(for screen: NSScreen, in displays: [SCDisplay]) -> SCDisplay? {
        guard let screenNumber = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID else {
            return displays.first
        }
        return displays.first(where: { $0.displayID == screenNumber }) ?? displays.first
    }
    
    /// Captures a screenshot of the area around the given screen point
    func capture(around point: CGPoint) async -> CGImage? {
        do {
            let content = try await getContent()
            
            guard !content.displays.isEmpty else {
                print("⚠️ No displays available")
                return nil
            }
            
            // Find which screen the mouse is on
            guard let screen = findScreen(for: point) else {
                print("⚠️ Could not find screen for point \(point)")
                return nil
            }
            
            guard let display = findDisplay(for: screen, in: content.displays) else {
                print("⚠️ Could not find SCDisplay for screen")
                return nil
            }
            
            // Convert AppKit coords (global, bottom-left origin) to display-local (top-left origin)
            let screenFrame = screen.frame
            let localX = point.x - screenFrame.origin.x
            let localY = screenFrame.height - (point.y - screenFrame.origin.y)
            
            let displayWidth = CGFloat(display.width)
            let displayHeight = CGFloat(display.height)
            
            // Scale factor (AppKit frame size may differ from display pixel count)
            let scaleX = displayWidth / screenFrame.width
            let scaleY = displayHeight / screenFrame.height
            
            // Scale local coordinates to display coordinates
            let displayX = localX * scaleX
            let displayY = localY * scaleY
            
            // Capture size in display coordinates
            let capW = captureSize.width * scaleX
            let capH = captureSize.height * scaleY
            
            // Calculate capture rect centered on cursor, clamped to display
            let rectX = max(0, min(displayX - capW / 2, displayWidth - capW))
            let rectY = max(0, min(displayY - capH / 2, displayHeight - capH))
            let rectW = min(capW, displayWidth)
            let rectH = min(capH, displayHeight)
            
            guard rectW > 10, rectH > 10 else { return nil }
            
            let sourceRect = CGRect(x: rectX, y: rectY, width: rectW, height: rectH)
            
            // Create filter for this specific display
            let filter = SCContentFilter(display: display, excludingWindows: [])
            
            let config = SCStreamConfiguration()
            config.sourceRect = sourceRect
            config.width = Int(rectW)
            config.height = Int(rectH)
            config.showsCursor = false
            
            let image = try await SCScreenshotManager.captureImage(
                contentFilter: filter,
                configuration: config
            )
            
            return image
            
        } catch {
            print("⚠️ Screen capture error: \(error)")
            return nil
        }
    }
}

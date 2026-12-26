import Foundation
import AppKit
import ScreenCaptureKit
import CoreGraphics

@MainActor
final class ScreenCapture {
    private let captureSize = CGSize(width: 400, height: 120)
    private var cachedContent: SCShareableContent?
    private var lastContentFetch: Date = .distantPast
    private let contentCacheDuration: TimeInterval = 10

    func checkPermission() -> Bool {
        CGPreflightScreenCaptureAccess()
    }

    func requestPermission() {
        CGRequestScreenCaptureAccess()
    }

    private func getContent() async throws -> SCShareableContent {
        let now = Date()
        if let cached = cachedContent, now.timeIntervalSince(lastContentFetch) < contentCacheDuration {
            return cached
        }
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        try Task.checkCancellation()
        cachedContent = content
        lastContentFetch = now
        return content
    }

    func capture(around point: CGPoint) async throws -> (image: CGImage, region: CaptureRegion)? {
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(point) }),
              let screenNumber = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
        else { return nil }

        let content = try await getContent()
        guard let display = content.displays.first(where: { $0.displayID == screenNumber }) else {
            // A display may have been added since the last lookup. Never
            // substitute another display, which could contain unrelated text.
            cachedContent = nil
            return nil
        }
        let displaySize = CGSize(width: display.width, height: display.height)
        guard let region = CaptureRegion(around: point, size: captureSize, screen: screen.frame, display: displaySize),
              region.sourceRect.width > 10, region.sourceRect.height > 10 else { return nil }

        let filter = SCContentFilter(display: display, excludingWindows: [])
        let config = SCStreamConfiguration()
        config.sourceRect = region.sourceRect
        config.width = Int(region.sourceRect.width)
        config.height = Int(region.sourceRect.height)
        config.showsCursor = false
        let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
        return (image, region)
    }
}

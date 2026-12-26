import AppKit
import ScreenCaptureKit

@MainActor
final class ScreenCapture {
    // Keep only the chosen display and filter. Do not retain the window list or titles.
    private struct Source {
        let display: CGDirectDisplayID
        let screenFrame: CGRect
        let size: CGSize
        let filter: SCContentFilter
        let expires: ContinuousClock.Instant
    }
    private var cached: Source?

    func reset() { cached = nil }

    func checkPermission() -> Bool { CGPreflightScreenCaptureAccess() }
    func requestPermission() { CGRequestScreenCaptureAccess() }

    private func source(for number: CGDirectDisplayID, frame: CGRect) async throws -> Source? {
        if let cached, cached.display == number, cached.screenFrame == frame, cached.expires > .now {
            return cached
        }

        let content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
        try Task.checkCancellation()
        // Never substitute another display, even if the original one just disconnected.
        guard let display = content.displays.first(where: { $0.displayID == number }) else {
            reset()
            return nil
        }
        let pid = ProcessInfo.processInfo.processIdentifier
        let ownApps = content.applications.filter { $0.processID == pid }
        let filter = SCContentFilter(display: display, excludingApplications: ownApps, exceptingWindows: [])
        let source = Source(display: number, screenFrame: frame,
                            size: CGSize(width: display.width, height: display.height),
                            filter: filter, expires: .now + .seconds(10))
        // An app with no on-screen windows may not yet appear in the list.
        // In that case a filter would miss the overlay when it first appears.
        cached = ownApps.isEmpty ? nil : source
        return source
    }

    func capture(around point: CGPoint, size: CGSize) async throws -> (image: CGImage, region: CaptureRegion)? {
        guard checkPermission(),
              let screen = NSScreen.screens.first(where: { $0.frame.contains(point) }),
              let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
        else { reset(); return nil }

        do {
            guard let source = try await source(for: number, frame: screen.frame),
                  let region = CaptureRegion(around: point, size: size, screen: source.screenFrame, display: source.size),
                  region.sourceRect.width > 10, region.sourceRect.height > 10 else { return nil }
            try Task.checkCancellation()
            let config = SCStreamConfiguration()
            config.sourceRect = region.sourceRect
            let pixels = region.outputPixels(scale: CGFloat(source.filter.pointPixelScale))
            config.width = Int(pixels.width)
            config.height = Int(pixels.height)
            config.showsCursor = false
            let image = try await SCScreenshotManager.captureImage(contentFilter: source.filter, configuration: config)
            try Task.checkCancellation()
            return (image, region)
        } catch {
            if !Task.isCancelled { reset() }
            throw error
        }
    }
}

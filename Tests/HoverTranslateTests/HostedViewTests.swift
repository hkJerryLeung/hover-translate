import AppKit
import SwiftUI
import XCTest
@testable import HoverTranslate

/// Only synthetic text, input and network responses. Never capture the desktop.
@MainActor
final class HostedViewTests: XCTestCase {
    private func renderDirectory() throws -> URL {
        guard let path = ProcessInfo.processInfo.environment["HT_TEST_RENDER_DIR"] else {
            throw XCTSkip("Set HT_TEST_RENDER_DIR to an empty private folder to render samples")
        }
        _ = NSApplication.shared
        return URL(fileURLWithPath: path, isDirectory: true)
    }

    private func sample(_ view: NSView, _ name: String, _ directory: URL) async throws {
        view.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(100))
        view.layoutSubtreeIfNeeded()
        view.displayIfNeeded()
        let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: bitmap)
        let data = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
        try data.write(to: directory.appendingPathComponent("\(name).png"), options: .withoutOverwriting)
    }

    private func click(_ x: CGFloat, _ y: CGFloat, in window: NSWindow) async throws {
        let position = CGPoint(x: x, y: window.frame.height - y)
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let event = try XCTUnwrap(NSEvent.mouseEvent(
                with: type, location: position, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
            ))
            window.sendEvent(event)
        }
        try await Task.sleep(for: .milliseconds(300))
    }

    private func descendants(_ view: NSView) -> [NSView] {
        [view] + view.subviews.flatMap(descendants)
    }

    func testSettings() async throws {
        let directory = try renderDirectory()
        let suite = "HoverTranslateUI.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var captures: [CGSize] = []
        var probes = 0
        let coordinator = TranslationCoordinator(
            defaults: defaults,
            service: TranslationService { _ in XCTFail("Unexpected translation"); throw CancellationError() },
            input: CaptureInput(
                selection: { probes += 1; return .empty },
                wordAt: { _, size in captures.append(size); return nil },
                mouseLocation: { .zero }
            )
        )
        coordinator.activate()
        defer { coordinator.deactivate() }
        let view = NSHostingView(rootView: SettingsView().environmentObject(coordinator).environment(\.colorScheme, .dark))
        let size = view.fittingSize
        let window = NSWindow(contentRect: CGRect(origin: .zero, size: size),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = view
        window.orderBack(nil)
        defer {
            window.orderOut(nil)
            window.contentView = nil
            window.close()
        }
        try await sample(view, "general", directory)
        try await click(332, 78, in: window)
        XCTAssertTrue(coordinator.isEnabled)
        XCTAssertFalse(coordinator.isActive)
        try await sample(view, "paused", directory)
        try await click(332, 78, in: window)
        XCTAssertTrue(coordinator.isActive)
        let control = try XCTUnwrap(descendants(view).compactMap { $0 as? NSSwitch }.first)
        control.performClick(nil)
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertFalse(coordinator.isEnabled)
        XCTAssertFalse(coordinator.isActive)
        XCTAssertFalse(defaults.bool(forKey: "isEnabled"))
        try await sample(view, "disabled", directory)
        control.performClick(nil)
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertTrue(coordinator.isActive)
        XCTAssertTrue(defaults.bool(forKey: "isEnabled"))
        try await click(28, 135, in: window)
        try await sample(view, "advanced", directory)
        try await click(445, 90, in: window)
        try await click(445, 158, in: window)
        try await click(445, 268, in: window)
        XCTAssertEqual(coordinator.capturePreferences.size, CGSize(width: 800, height: 300))
        XCTAssertEqual(coordinator.capturePreferences.interval, 1)
        XCTAssertEqual(CapturePreferences(defaults: defaults), coordinator.capturePreferences)
        XCTAssertEqual(captures.last, CGSize(width: 800, height: 300))
        let old = probes
        try await Task.sleep(for: .milliseconds(310))
        XCTAssertEqual(probes, old)
        try await sample(view, "adjusted", directory)
        try await click(28, 181, in: window)
        try await sample(view, "about", directory)
    }

    private final class SamplePanel: OverlayPanel {
        override func orderFrontRegardless() { orderBack(nil) }
    }

    func testOverlaySizing() async throws {
        let directory = try renderDirectory()
        let frame = try XCTUnwrap(NSScreen.screens.first?.visibleFrame)
        let anchor = CGPoint(x: frame.midX, y: frame.midY)
        let panel = SamplePanel()
        panel.isReleasedWhenClosed = false
        defer { panel.orderOut(nil); panel.close() }
        let view = try XCTUnwrap(panel.contentView)
        let samples = [
            ("word", "Editing", "剪接"),
            ("sentence", "The editor returned to the first scene and trimmed three frames from the cut.",
             "剪接師回到第一場，把剪接點往前移了三格，讓下一個鏡頭提早開始。"),
            ("paragraph", "The last train of the day slid into the station. A runner stepped aboard just in time.",
             "尾班車緩緩駛進車站。有人趕在閘門關上前跳上了車。\n\n他扶著車門旁邊的欄杆，回頭看看月台上的朋友，揮手道別。"),
            ("long", "Storyboard\nShot list", (1...60).map { "鏡頭 \($0)　主角推開剪接室的門，在電腦前坐下。" }.joined(separator: "\n"))
        ]
        var heights: [CGFloat] = []
        for (name, source, output) in samples {
            let result = TranslationResult(originalText: source, translatedText: output, isLoading: false)
            panel.showNear(point: anchor, result: result)
            try await Task.sleep(for: .milliseconds(180))
            try await sample(view, name, directory)
            heights.append(panel.frame.height)
            XCTAssertTrue(frame.contains(panel.frame))
            XCTAssertFalse(panel.frame.contains(anchor))
        }
        print("Panel heights", heights)
        XCTAssertGreaterThan(heights[1], heights[0])
        XCTAssertGreaterThan(heights[2], heights[1])
        let scroll = try XCTUnwrap(descendants(view).compactMap { $0 as? NSScrollView }.first)
        let document = try XCTUnwrap(scroll.documentView)
        XCTAssertGreaterThan(document.bounds.height, panel.frame.height * 2)
        let end = document.bounds.height - scroll.contentView.bounds.height
        scroll.contentView.scroll(to: CGPoint(x: 0, y: end))
        scroll.reflectScrolledClipView(scroll.contentView)
        try await sample(view, "scrolled", directory)
        XCTAssertEqual(scroll.contentView.bounds.minY, end, accuracy: 1)
        XCTAssertFalse(panel.ignoresMouseEvents)
        let replacement = TranslationResult(originalText: "Alternate take",
            translatedText: (1...35).map { "另一個版本，第 \($0) 行。" }.joined(separator: "\n"), isLoading: false)
        panel.showNear(point: anchor, result: replacement)
        try await sample(view, "replacement", directory)
        let updated = try XCTUnwrap(descendants(view).compactMap { $0 as? NSScrollView }.first)
        XCTAssertEqual(updated.contentView.bounds.minY, 0, accuracy: 1)
        panel.hideOverlay()
        XCTAssertFalse(panel.isVisible)
        XCTAssertNil(panel.displayedResult)

        let word = TranslationResult(originalText: "owl", translatedText: "貓頭鷹", isLoading: false, isSelection: false)
        panel.showNear(point: anchor, result: word)
        XCTAssertTrue(panel.ignoresMouseEvents)
        panel.hideOverlay()
        panel.showNear(point: anchor, result: word)
        try await Task.sleep(for: .milliseconds(240))
        XCTAssertTrue(panel.isVisible)
        XCTAssertEqual(panel.displayedResult?.translatedText, "貓頭鷹")
        let waiting = TranslationResult(originalText: "next", translatedText: "", isLoading: true)
        panel.showNear(point: anchor, result: waiting)
        try await sample(view, "loading", directory)
        XCTAssertTrue(panel.displayedResult?.isLoading == true)
        panel.showNear(point: CGPoint(x: CGFloat.nan, y: -1), result: word)
        XCTAssertFalse(panel.isVisible)
        XCTAssertNil(panel.displayedResult)
    }
}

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
            selectedText: { probes += 1; return nil },
            wordAt: { _, size in captures.append(size); return nil },
            mouseLocation: { .zero }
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
}

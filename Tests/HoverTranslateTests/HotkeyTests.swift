import AppKit
import XCTest
@testable import HoverTranslate

@MainActor
final class HotkeyTests: XCTestCase {
    // Deliver synthetic modifiers and key codes directly. Do not register a monitor.
    private func event(_ flags: NSEvent.ModifierFlags, key: UInt16? = nil, repeated: Bool = false) throws -> NSEvent {
        try XCTUnwrap(NSEvent.keyEvent(
            with: key == nil ? .flagsChanged : .keyDown, location: .zero,
            modifierFlags: flags, timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: 0, context: nil, characters: "", charactersIgnoringModifiers: "",
            isARepeat: repeated, keyCode: key ?? 58
        ))
    }

    func testCommandReleasedFirstDoesNotStartPronunciation() async throws {
        let manager = HotkeyManager()
        var calls: [String] = []
        manager.onToggle = { calls.append("toggle") }
        manager.onOptionKeyDown = { calls.append("start") }
        manager.onOptionKeyUp = { calls.append("stop") }
        manager.handleFlags(try event([.command]))
        manager.handleFlags(try event([.command, .option]))
        XCTAssertTrue(manager.handleKeyDown(try event([.command, .option], key: 17)))
        XCTAssertTrue(manager.handleKeyDown(try event([.command, .option], key: 17, repeated: true)))
        manager.handleFlags(try event([.option]))
        try await Task.sleep(for: .milliseconds(260))
        manager.handleFlags(try event([]))
        XCTAssertEqual(calls, ["toggle"])
    }

    func testQuickOptionChordsAndTapsAreSilentAndPassThrough() async throws {
        let manager = HotkeyManager()
        manager.onToggle = { XCTFail("Unexpected toggle") }
        manager.onOptionKeyDown = { XCTFail("A chord triggered speech") }
        manager.onOptionKeyUp = { XCTFail("Unpaired release") }
        manager.handleFlags(try event([.option]))
        manager.handleFlags(try event([]))
        for flags: NSEvent.ModifierFlags in [[.control], [.command], [.shift], [.function]] {
            manager.handleFlags(try event([.option]))
            manager.handleFlags(try event(flags.union(.option)))
            manager.handleFlags(try event([.option]))
            manager.handleFlags(try event([]))
        }
        manager.handleFlags(try event(.option))
        XCTAssertFalse(manager.handleKeyDown(try event([.option], key: 0)))
        XCTAssertFalse(manager.handleKeyDown(try event([.option, .command, .shift], key: 17)))
        try await Task.sleep(for: .milliseconds(260))
        manager.handleFlags(try event([]))
    }

    func testOptionHoldStartsOnceAndStopsOnReleaseOrChord() async throws {
        let manager = HotkeyManager()
        var calls: [Bool] = []
        manager.onOptionKeyDown = { calls.append(true) }
        manager.onOptionKeyUp = { calls.append(false) }
        manager.handleFlags(try event(.option))
        manager.handleFlags(try event([.option, .capsLock]))
        try await Task.sleep(for: .milliseconds(260))
        XCTAssertEqual(calls, [true])
        manager.handleFlags(try event([]))
        manager.handleFlags(try event([]))
        XCTAssertEqual(calls, [true, false])
        manager.handleFlags(try event(.option))
        try await Task.sleep(for: .milliseconds(260))
        XCTAssertFalse(manager.handleKeyDown(try event(.option, key: 1)))
        XCTAssertEqual(calls, [true, false, true, false])
        manager.handleFlags(try event([]))
        manager.handleFlags(try event(.option))
        manager.stopListening()
        try await Task.sleep(for: .milliseconds(240))
        XCTAssertEqual(calls, [true, false, true, false])
    }
}

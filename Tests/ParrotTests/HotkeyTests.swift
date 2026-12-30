import CoreGraphics
import XCTest
@testable import ParrotCore

final class HotkeyTests: XCTestCase {
    func testNamesRoundTrip() {
        for name in HotkeyKey.allCases.map(\.rawValue) + ["control+option", "fn+shift", "control+option+space", "f5", "command+-", "shift+f13", "option+keypad-0"] {
            XCTAssertEqual(Hotkey(name: name)?.name, name)
        }
        XCTAssertEqual(Hotkey(name: "space+option+control")?.name, "control+option+space")
    }

    func testUnusableNames() {
        for name in ["", "a", "space", "shift+a", "option", "a+b", "control+", "fn+a", "command+v", "caps-lock", "control+bogus"] {
            XCTAssertNil(Hotkey(name: name), name)
        }
    }

    func testDisplayNames() {
        XCTAssertEqual(Hotkey(name: "control+option+space")?.displayName, "⌃⌥Space")
        XCTAssertEqual(Hotkey(name: "command+shift+d")?.shortName, "⇧⌘D")
        XCTAssertEqual(Hotkey(name: "right-option")?.displayName, "Right Option (⌥)")
    }

    func testEachKeyHasOneName() {
        XCTAssertEqual(Set(KeyName.all.map(\.keycode)).count, KeyName.all.count)
        XCTAssertEqual(Set(KeyName.all.map(\.name)).count, KeyName.all.count)
    }

    func testCarbonModifiers() {
        XCTAssertEqual(ShortcutRegistration.carbonModifiers([.control, .option, .shift, .command]), 0x1B00)
        XCTAssertEqual(ShortcutRegistration.carbonModifiers([]), 0)
    }

    /// Registers with macOS for real, and gives the shortcut back.
    func testRegistersAShortcut() {
        let shortcut = KeyShortcut(keycode: 105, modifiers: [.control, .option, .shift])
        var registration = ShortcutRegistration(shortcut) { _ in }
        XCTAssertNotNil(registration)
        registration = nil
        XCTAssertNotNil(ShortcutRegistration(shortcut) { _ in })
    }

    // MARK: - Recording

    func testRecordsOneModifierOnItsOwnSide() {
        var capture = HotkeyCapture()
        XCTAssertEqual(capture.flagsChanged(keycode: 61, flags: .maskAlternate), .waiting)
        XCTAssertEqual(capture.flagsChanged(keycode: 61, flags: []), .captured(.modifier(.rightOption)))
    }

    func testRecordsModifiersTogetherWhenTheLastIsLetGo() {
        var capture = HotkeyCapture()
        XCTAssertEqual(capture.flagsChanged(keycode: 59, flags: .maskControl), .waiting)
        XCTAssertEqual(capture.flagsChanged(keycode: 58, flags: [.maskControl, .maskAlternate]), .waiting)
        XCTAssertEqual(capture.flagsChanged(keycode: 59, flags: .maskAlternate), .waiting)
        XCTAssertEqual(capture.flagsChanged(keycode: 58, flags: []), .captured(.modifiers([.control, .option])))
    }

    func testRecordsAKeyAtOnce() {
        var capture = HotkeyCapture()
        XCTAssertEqual(capture.flagsChanged(keycode: 59, flags: .maskControl), .waiting)
        XCTAssertEqual(
            capture.keyDown(keycode: 49, flags: .maskControl),
            .captured(.shortcut(KeyShortcut(keycode: 49, modifiers: .control)))
        )
        // Function keys carry the fn flag by themselves.
        XCTAssertEqual(
            capture.keyDown(keycode: 96, flags: .maskSecondaryFn),
            .captured(.shortcut(KeyShortcut(keycode: 96, modifiers: [])))
        )
    }

    func testRefusesAKeyThatTypesAndGoesOn() {
        var capture = HotkeyCapture()
        XCTAssertEqual(capture.flagsChanged(keycode: 56, flags: .maskShift), .waiting)
        guard case .refused = capture.keyDown(keycode: 0, flags: .maskShift) else { return XCTFail("⇧A was taken") }
        // Letting go of ⇧ afterwards doesn't pick ⇧.
        XCTAssertEqual(capture.flagsChanged(keycode: 56, flags: []), .waiting)
        XCTAssertEqual(capture.flagsChanged(keycode: 56, flags: .maskShift), .waiting)
        XCTAssertEqual(capture.flagsChanged(keycode: 56, flags: []), .captured(.modifier(.leftShift)))
    }

    func testEscapeCancels() {
        var capture = HotkeyCapture()
        XCTAssertEqual(capture.keyDown(keycode: 53, flags: []), .cancelled)
    }

    func testCapsLockIsNotAHotkey() {
        var capture = HotkeyCapture()
        XCTAssertEqual(capture.flagsChanged(keycode: 57, flags: .maskAlphaShift), .waiting)
        XCTAssertEqual(capture.flagsChanged(keycode: 57, flags: []), .waiting)
    }
}

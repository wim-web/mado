import XCTest
@testable import MadoCore

final class ReferenceShortcutsTests: XCTestCase {
    func testUnconfiguredReferencesUseTheAltTabDefaultAndLeaveRectangleBindingsUnspecified() {
        let shortcuts = ReferenceShortcuts(altTab: [:], rectangle: [:])

        XCTAssertEqual(shortcuts.cycle, Shortcut(keyCode: 48, modifiers: Shortcut.option, display: "⌥⇥"))
        XCTAssertTrue(shortcuts.rectangle.isEmpty)
        XCTAssertTrue(shortcuts.disabled.isEmpty)
        XCTAssertTrue(shortcuts.repeatResize)
    }

    func testAltTabUsesConfiguredHoldWithTheDefaultNextWindowKey() {
        let shortcuts = ReferenceShortcuts(altTab: ["holdShortcut": ["string": "⇧⌥"]], rectangle: [:])

        XCTAssertEqual(shortcuts.cycle,
                       Shortcut(keyCode: 48, modifiers: Shortcut.shift | Shortcut.option, display: "⌥⇧⇥"))
    }

    func testAltTabCombinesHoldModifiersAndTheConfiguredNextWindowChord() {
        let shortcuts = ReferenceShortcuts(altTab: [
            "holdShortcut": ["string": "⌃"],
            "nextWindowShortcut": ["string": "⌘F13"],
        ], rectangle: [:])

        XCTAssertEqual(shortcuts.cycle,
                       Shortcut(keyCode: 105, modifiers: Shortcut.control | Shortcut.cmd, display: "⌃⌘F13"))
    }

    func testRectangleImportsExplicitCocoaBindingsAndTracksEmptyBindings() {
        let shortcuts = ReferenceShortcuts(altTab: [:], rectangle: [
            "firstTwoThirds": ["keyCode": 118.0, "modifierFlags": Double((15 << 17) | 0x100)],
            "previousDisplay": ["keyCode": 121, "modifierFlags": 1 << 20],
            "topRight": [String: Int](),
            "unknownAction": ["keyCode": 120, "modifierFlags": 1 << 20],
        ])

        XCTAssertEqual(shortcuts.rectangle, [
            "firstTwoThirds": Shortcut(keyCode: 118, modifiers: Shortcut.control | Shortcut.option | Shortcut.shift | Shortcut.cmd,
                                       display: "⌃⌥⇧⌘F4"),
            "previousDisplay": Shortcut(keyCode: 121, modifiers: Shortcut.cmd, display: "⌘Page Down"),
        ])
        XCTAssertEqual(shortcuts.disabled, ["topRight"])
        XCTAssertNil(shortcuts.rectangle["leftHalf"])
    }

    func testMalformedRectangleBindingsLeaveActionsUnspecified() {
        let shortcuts = ReferenceShortcuts(altTab: [:], rectangle: [
            "maximizeHeight": ["keyCode": -1, "modifierFlags": 1 << 19],
            "centerThird": ["keyCode": 35.5, "modifierFlags": 1 << 19],
            "smaller": ["keyCode": true, "modifierFlags": 1 << 19] as [String: Any],
            "restore": ["keyCode": 14],
        ])

        XCTAssertTrue(shortcuts.rectangle.isEmpty)
        XCTAssertTrue(shortcuts.disabled.isEmpty)
    }

    func testRectangleRepeatModesFollowWhetherTheModeResizes() {
        for mode in 0...6 {
            let shortcuts = ReferenceShortcuts(altTab: [:], rectangle: ["subsequentExecutionMode": mode])

            XCTAssertEqual(shortcuts.repeatResize, [0, 3, 5].contains(mode), "Mode \(mode)")
        }
    }
}

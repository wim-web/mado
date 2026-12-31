import XCTest
@testable import MadoCore

final class ControlProfileTests: XCTestCase {
    private let cycle = Shortcut(keyCode: 48, modifiers: Shortcut.control, display: "⌃⇥")

    func testFirstLaunchUsesBuiltInShortcuts() {
        let profile = ControlProfile.starting(from: nil)
        XCTAssertNil(profile.error)
        XCTAssertEqual(profile.cycle, Shortcut(keyCode: 48, modifiers: Shortcut.option, display: "⌥⇥"))
        XCTAssertEqual(profile.placements, PlacementSettings())
        XCTAssertEqual(profile.placements.shortcut(for: .builtIn(.leftHalf))?.display, "⌃⌥←")
        XCTAssertNil(profile.placements.shortcut(for: .builtIn(.firstThird)))
    }

    func testReadableKeyNamesPreserveStoredShortcuts() throws {
        let chord = Shortcut(keyCode: 40, modifiers: Shortcut.option | Shortcut.cmd, display: "⌥⌘K")
        XCTAssertEqual(chord.keyNames, ["⌥ Option", "⌘ Command", "K"])
        XCTAssertEqual(chord.readableDisplay, "⌥ Option + ⌘ Command + K")
        XCTAssertEqual(cycle.keyNames, ["⌃ Control", "⇥ Tab"])
        XCTAssertEqual(cycle.reversedCycle.keyNames, ["⌃ Control", "⇧ Shift", "⇥ Tab"])
        XCTAssertEqual(Placement.builtIn(.leftHalf).defaultShortcut?.keyNames, ["⌃ Control", "⌥ Option", "←"])

        let saved = Shortcut(keyCode: 121, modifiers: Shortcut.control | Shortcut.option | Shortcut.shift | Shortcut.cmd,
                             display: "⌃⌥⇧⌘Page Down")
        let restored = try JSONDecoder().decode(Shortcut.self, from: JSONEncoder().encode(saved))
        XCTAssertEqual(restored.keyNames, ["⌃ Control", "⌥ Option", "⇧ Shift", "⌘ Command", "⇟ Page Down"])
        XCTAssertEqual(restored.display, "⌃⌥⇧⌘Page Down")
    }

    func testSpecialKeyCaptionsKeepSymbolsAndNamesTogether() {
        for (code, key, caption): (UInt32, String, String) in [
            (48, "Tab", "⇥ Tab"), (36, "↩", "↩ Return"), (51, "⌫", "⌫ Delete"),
            (117, "⌦", "⌦ Forward Delete"), (53, "⎋", "⎋ Esc"), (49, "Space", "␣ Space"),
            (30, "]", "]"), (102, "英数", "英数"), (124, "→", "→")
        ] {
            let shortcut = Shortcut(keyCode: code, modifiers: Shortcut.cmd, display: "⌘" + key)
            XCTAssertEqual(shortcut.keyNames, ["⌘ Command", caption])
        }
    }

    func testRetainsExplicitBindingsDisabledActionsAndCustomGeometryOnUpgrade() throws {
        var old = PlacementSettings()
        let key = Shortcut(keyCode: 40, modifiers: Shortcut.control | Shortcut.shift, display: "⌃⇧K")
        old.setShortcut(key, for: .builtIn(.leftHalf))
        old.setShortcut(nil, for: .builtIn(.rightHalf))
        old.custom.append(CustomPlacement(name: "Work", x: 8, y: 12, width: 60, height: 56))
        let saved = ControlProfile(cycle: cycle, placements: old)
        let data = try JSONEncoder().encode(saved)
        let migrated = ControlProfile.starting(from: try JSONDecoder().decode(ControlProfile.self, from: data))
        XCTAssertEqual(migrated.placements.shortcut(for: .builtIn(.leftHalf)), key)
        XCTAssertNil(migrated.placements.shortcut(for: .builtIn(.rightHalf)))
        XCTAssertEqual(migrated.placements.custom, old.custom)
        XCTAssertEqual(migrated.cycle, cycle)
        XCTAssertEqual(ControlProfile.starting(from: migrated), saved)
    }

    func testReverseChordCannotStealLayoutBinding() {
        var settings = PlacementSettings()
        settings.setShortcut(cycle.reversedCycle, for: .builtIn(.leftHalf))
        XCTAssertNotNil(ControlProfile(cycle: cycle, placements: settings).error)
        settings.setShortcut(cycle, for: .builtIn(.leftHalf))
        XCTAssertNotNil(ControlProfile(cycle: cycle, placements: settings).error)
        XCTAssertNotNil(ControlProfile(cycle: cycle.reversedCycle, placements: .init()).error)
    }

    func testSavedUnassignedCycleIsPreserved() {
        let saved = ControlProfile(cycle: nil, placements: PlacementSettings())
        XCTAssertEqual(ControlProfile.starting(from: saved), saved)
    }

    func testInvalidCycleDoesNotOverwriteSavedPlacementsOrStealOptionTab() {
        var placements = PlacementSettings()
        placements.setShortcut(ControlProfile.defaultCycle, for: .builtIn(.leftHalf))
        let invalid = ControlProfile(cycle: cycle.reversedCycle, placements: placements)
        let profile = ControlProfile.starting(from: invalid)
        XCTAssertNil(profile.error)
        XCTAssertNil(profile.cycle)
        XCTAssertEqual(profile.placements, placements)
    }
}

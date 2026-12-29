import XCTest
@testable import MadoCore

final class ControlProfileTests: XCTestCase {
    let reference = ReferenceShortcuts(altTab: ["holdShortcut": ["string": "⌃"]], rectangle: [
        "leftHalf": ["keyCode": 123, "modifierFlags": 0x140000],
        "rightHalf": ["keyCode": 124, "modifierFlags": 0x140000],
        "firstThird": ["keyCode": 124, "modifierFlags": 0xC0000],
        "center": [String: Int]()
    ])

    func testSwitchingAndManualLauncherCoexist() throws {
        let profile = ControlProfile.starting(from: nil, legacy: nil, reference: reference)
        let forward = try XCTUnwrap(profile.cycle)
        XCTAssertNil(profile.error)
        XCTAssertEqual(forward.display, "⌃⇥")
        XCTAssertEqual(forward.reversedCycle.display, "⌃⇧⇥")
        XCTAssertNotEqual(forward, profile.launcher)
        XCTAssertEqual(profile.placements.shortcut(for: .builtIn(.firstThird))?.keyCode, 124)
        XCTAssertNil(profile.placements.shortcut(for: .builtIn(.center)))
        XCTAssertNil(reference.initialShortcut(for: .builtIn(.center)))
        XCTAssertEqual(reference.initialShortcut(for: .builtIn(.firstThird)), reference.rectangle["firstThird"])
        XCTAssertEqual(profile.placements.shortcut(for: .builtIn(.rightHalf))?.modifiers, Shortcut.control | Shortcut.cmd)
    }

    func testRetainsExplicitBindingsDisabledActionsAndCustomGeometryOnUpgrade() throws {
        var old = PlacementSettings()
        let key = Shortcut(keyCode: 40, modifiers: Shortcut.control | Shortcut.shift, display: "⌃⇧K")
        old.setShortcut(key, for: .builtIn(.leftHalf))
        old.setShortcut(nil, for: .builtIn(.rightHalf))
        old.custom.append(CustomPlacement(name: "Work", x: 8, y: 12, width: 60, height: 56))
        let saved = ControlProfile(launcher: .defaultShortcut, cycle: nil, placements: old)
        let data = try JSONEncoder().encode(saved)
        let migrated = ControlProfile.starting(from: try JSONDecoder().decode(ControlProfile.self, from: data),
                                              legacy: nil, reference: reference)
        XCTAssertEqual(migrated.placements.shortcut(for: .builtIn(.leftHalf)), key)
        XCTAssertNil(migrated.placements.shortcut(for: .builtIn(.rightHalf)))
        XCTAssertEqual(migrated.placements.custom, old.custom)
        XCTAssertEqual(migrated.cycle, reference.cycle)
        let different = ReferenceShortcuts(altTab: [:], rectangle: [:])
        XCTAssertEqual(ControlProfile.starting(from: migrated, legacy: nil, reference: different), migrated)
    }

    func testReverseChordCannotStealLayoutBinding() {
        var settings = PlacementSettings()
        settings.setShortcut(reference.cycle.reversedCycle, for: .builtIn(.leftHalf))
        XCTAssertNotNil(ControlProfile(launcher: .defaultShortcut, cycle: reference.cycle, placements: settings).error)
        XCTAssertNotNil(ControlProfile(launcher: reference.cycle, cycle: reference.cycle, placements: .init()).error)
    }

    func testConcurrentReferenceAppOnlyOwnsSharedBindingsWhileRunning() throws {
        let left = try XCTUnwrap(reference.rectangle["leftHalf"])
        for chord in [reference.cycle, reference.cycle.reversedCycle] {
            XCTAssertEqual(reference.owner(of: chord, altTabRunning: true, rectangleRunning: false), "AltTab")
            XCTAssertNil(reference.owner(of: chord, altTabRunning: false, rectangleRunning: true))
        }
        XCTAssertEqual(reference.owner(of: left, altTabRunning: false, rectangleRunning: true), "Rectangle")
        XCTAssertNil(reference.owner(of: left, altTabRunning: true, rectangleRunning: false))
        XCTAssertNil(reference.owner(of: .defaultShortcut, altTabRunning: true, rectangleRunning: true))
    }
}

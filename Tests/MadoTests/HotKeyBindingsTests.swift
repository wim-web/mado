import XCTest
import MadoCore
@testable import Mado

final class HotKeyBindingsTests: XCTestCase {
    @MainActor
    func testResetUsesBuiltInBindingsAndLeavesOtherActionsAlone() async {
        let model = PrefsModel(autoRestore: false)
        let left = Placement.builtIn(.leftHalf)
        let right = Placement.builtIn(.rightHalf)
        model.cycleKey = Shortcut(keyCode: 48, modifiers: Shortcut.control, display: "⌃⇥")
        model.placements.setShortcut(Shortcut(keyCode: 123, modifiers: Shortcut.cmd | Shortcut.shift, display: "⇧⌘←"), for: left)
        model.placements.setShortcut(nil, for: right)
        model.resetShortcut(for: .cycle)
        model.resetShortcut(for: .placement(left))
        XCTAssertEqual(model.cycleKey, ControlProfile.defaultCycle)
        XCTAssertEqual(model.placements.shortcut(for: left), left.defaultShortcut)
        XCTAssertNil(model.placements.shortcut(for: right))
    }

    func testOldProfilesRetainCycleAndPlacementsWithoutRegisteringPanelKeys() throws {
        let cycle = Shortcut(keyCode: 48, modifiers: Shortcut.control, display: "⌃⇥")
        let previousKey = Shortcut(keyCode: 40, modifiers: Shortcut.option | Shortcut.cmd, display: "⌥⌘K")
        let custom = CustomPlacement(name: "作業用", x: 10, y: 10, width: 80, height: 80)
        var placements = PlacementSettings()
        placements.custom = [custom]
        placements.setShortcut(nil, for: .builtIn(.leftHalf))
        placements.setShortcut(Shortcut(keyCode: 8, modifiers: Shortcut.cmd | Shortcut.shift, display: "⇧⌘C"),
                               for: .custom(custom))

        struct OldProfile: Encodable {
            let launcher: Shortcut
            let cycle: Shortcut
            let placements: PlacementSettings
        }
        for key in [previousKey, Shortcut(keyCode: 14, modifiers: Shortcut.option, display: "⌥E")] {
            let data = try JSONEncoder().encode(OldProfile(launcher: key, cycle: cycle, placements: placements))
            let saved = try JSONDecoder().decode(ControlProfile.self, from: data)
            let profile = ControlProfile.starting(from: saved)
            XCTAssertEqual(profile.placements, placements)
            XCTAssertEqual(profile.bindings[.cycle(reverse: false)], cycle)
            XCTAssertEqual(profile.bindings[.cycle(reverse: true)], cycle.reversedCycle)
            XCTAssertNil(profile.bindings[.placement(LayoutKind.leftHalf.rawValue)])
            XCTAssertEqual(profile.bindings[.placement(custom.id.uuidString)], placements.shortcut(for: .custom(custom)))
            XCTAssertFalse(profile.bindings.values.contains { $0.matches(key) })
            let encoded = try JSONSerialization.jsonObject(with: JSONEncoder().encode(profile)) as? [String: Any]
            XCTAssertNil(encoded?["launcher"])
        }

        var fresh = ControlProfile.starting(from: nil).placements
        XCTAssertNil(fresh.match(keyCode: previousKey.keyCode, modifiers: previousKey.modifiers))
        fresh.setShortcut(previousKey, for: .builtIn(.center))
        let reassigned = ControlProfile(cycle: cycle, placements: fresh)
        XCTAssertNil(reassigned.error)
        XCTAssertEqual(reassigned.bindings[.placement(LayoutKind.center.rawValue)], previousKey)
    }
}

import XCTest
import MadoCore
@testable import Mado

final class PlacementRepeatEditorTests: XCTestCase {
    @MainActor
    func testSavingASequenceChangesOnlyThatActionAndKeepsKeys() async throws {
        let model = PrefsModel(autoRestore: false)
        let left = Placement.builtIn(.leftHalf)
        let right = Placement.builtIn(.rightHalf)
        let key = Shortcut(keyCode: 123, modifiers: Shortcut.shift | Shortcut.cmd, display: "⇧⌘←")
        model.placements.setShortcut(key, for: left)
        model.cycleKey = ControlProfile.defaultCycle
        var stored: ControlProfile?
        model.onApply = { profile in stored = profile; return nil }

        XCTAssertNil(model.saveSteps([.percent(60), .percent(75)], for: left))
        XCTAssertNil(model.saveSteps([], for: right))
        let profile = try XCTUnwrap(stored)
        XCTAssertEqual(profile.placements.steps(for: left), [.percent(60), .percent(75)])
        XCTAssertEqual(profile.placements.steps(for: right), [])
        XCTAssertEqual(profile.bindings[.placement(left.id)], key)
        XCTAssertEqual(profile.cycle, ControlProfile.defaultCycle)
        XCTAssertEqual(model.placements.repeatSummary(for: left), "1/2→60%→75%")
        XCTAssertEqual(model.placements.repeatSummary(for: right), "毎回同じ")

        model.onApply = { _ in "保存失敗" }
        XCTAssertEqual(model.saveSteps([], for: left), "保存失敗")
        XCTAssertEqual(model.placements, profile.placements)
    }
}

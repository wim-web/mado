import Foundation
import XCTest
@testable import MadoCore

final class PlacementTests: XCTestCase {
    func testBuiltInBindingsAndExactMatching() {
        let settings = PlacementSettings()
        let modifiers = Shortcut.control | Shortcut.option
        let keys: [UInt32] = [123, 124, 126, 125, 46, 8, 18, 19, 20, 21]
        let labels = ["←", "→", "↑", "↓", "M", "C", "1", "2", "3", "4"]
        XCTAssertEqual(settings.placements, LayoutKind.allCases.map(Placement.builtIn))
        for (index, placement) in settings.placements.enumerated() {
            XCTAssertEqual(settings.shortcut(for: placement),
                           Shortcut(keyCode: keys[index], modifiers: modifiers, display: "⌃⌥" + labels[index]))
            XCTAssertEqual(settings.match(keyCode: keys[index], modifiers: modifiers), placement)
            XCTAssertNil(settings.match(keyCode: keys[index], modifiers: Shortcut.option))
            XCTAssertNil(settings.match(keyCode: keys[index], modifiers: modifiers | Shortcut.shift))
        }
        XCTAssertNil(settings.validationError(launcher: .defaultShortcut))
    }

    func testCustomTopLeftPercentagesUseVisibleFrame() {
        let custom = CustomPlacement(name: "左上", x: 10, y: 15, width: 45, height: 25)
        let placement = Placement.custom(custom)
        let screen = CGRect(x: -1000, y: -500, width: 800, height: 1200)
        XCTAssertTrue(custom.isValid)
        XCTAssertEqual(placement.glyphRect, CGRect(x: 0.1, y: 0.6, width: 0.45, height: 0.25))
        XCTAssertEqual(placement.frame(visibleFrame: screen, currentFrame: .zero),
                       CGRect(x: -920, y: 220, width: 360, height: 300))
    }

    func testInvalidCustomRectAndNameAreRejected() {
        var settings = PlacementSettings()
        var custom = CustomPlacement(name: " ", x: 0, y: 0, width: 100, height: 100)
        settings.custom = [custom]
        XCTAssertNotNil(settings.validationError(launcher: .defaultShortcut))
        custom.name = "全面"
        XCTAssertTrue(custom.isValid)
        custom.x = 1
        XCTAssertFalse(custom.isValid)
        custom.x = Int.max
        XCTAssertFalse(custom.isValid)
        custom.x = 0
        custom.height = 0
        XCTAssertFalse(custom.isValid)
    }

    func testDisabledDefaultAndCustomBindingPersistAndCanBeReset() throws {
        var settings = PlacementSettings()
        let builtIn = Placement.builtIn(.leftHalf)
        let custom = CustomPlacement(name: "左半分", x: 0, y: 0, width: 50, height: 100)
        let placement = Placement.custom(custom)
        let shortcut = try XCTUnwrap(builtIn.defaultShortcut)
        settings.custom = [custom]
        settings.setShortcut(nil, for: builtIn)
        settings.setShortcut(shortcut, for: placement)

        let data = try JSONEncoder().encode(settings)
        var restored = try JSONDecoder().decode(PlacementSettings.self, from: data)
        XCTAssertEqual(restored.placements.last, placement)
        XCTAssertNil(restored.shortcut(for: builtIn))
        XCTAssertEqual(restored.match(keyCode: shortcut.keyCode, modifiers: shortcut.modifiers), placement)

        restored.removeCustom(id: custom.id)
        XCTAssertNil(restored.match(keyCode: shortcut.keyCode, modifiers: shortcut.modifiers))
        restored.custom = [custom]
        XCTAssertNil(restored.shortcut(for: placement))
        restored.resetShortcut(for: builtIn)
        XCTAssertEqual(restored.match(keyCode: shortcut.keyCode, modifiers: shortcut.modifiers), builtIn)
    }

    func testBindingConflictsIgnoreDisplayLabels() throws {
        var settings = PlacementSettings()
        let placement = Placement.builtIn(.leftHalf)
        let anotherPlacement = Placement.builtIn(.rightHalf)
        var shortcut = try XCTUnwrap(settings.shortcut(for: placement))
        shortcut.display = "別の表記"
        XCTAssertNotNil(settings.validationError(launcher: shortcut))
        settings.setShortcut(shortcut, for: anotherPlacement)
        XCTAssertNotNil(settings.validationError(launcher: .defaultShortcut))
        settings.setShortcut(nil, for: placement)
        XCTAssertNil(settings.validationError(launcher: .defaultShortcut))
    }

    func testExistingSystemBindingsAreOptIn() {
        var settings = PlacementSettings()
        XCTAssertFalse(settings.placements.compactMap(settings.shortcut).contains(where: \.conflictsWithReserved))
        let launcher = Shortcut(keyCode: 48, modifiers: Shortcut.control, display: "⌃⇥")
        let left = Shortcut(keyCode: 123, modifiers: Shortcut.control | Shortcut.cmd, display: "⌃⌘←")
        settings.setShortcut(left, for: .builtIn(.leftHalf))
        XCTAssertNil(settings.validationError(launcher: launcher))
        XCTAssertEqual(settings.match(keyCode: 123, modifiers: left.modifiers), .builtIn(.leftHalf))
    }

    func testUnsupportedAndReservedBindingsAreRejected() {
        var settings = PlacementSettings()
        let placement = Placement.builtIn(.leftHalf)
        let ctrlOpt = Shortcut.control | Shortcut.option
        let invalid: [(UInt32, UInt32)] = [
            (0, 0), (0, Shortcut.shift), (0, Shortcut.cmd | 1), (UInt32.max, Shortcut.cmd),
            (3, ctrlOpt), (7, ctrlOpt), (32, ctrlOpt),
            (43, Shortcut.cmd), (6, Shortcut.cmd), (12, Shortcut.cmd), (1, Shortcut.cmd),
            (53, Shortcut.option), (36, Shortcut.option), (76, Shortcut.option)
        ]
        for (code, modifiers) in invalid {
            let shortcut = Shortcut(keyCode: code, modifiers: modifiers, display: "")
            settings.setShortcut(shortcut, for: placement)
            XCTAssertNotNil(settings.validationError(launcher: .defaultShortcut),
                            "Expected a validation error for \(code) + \(modifiers)")
        }
    }
}

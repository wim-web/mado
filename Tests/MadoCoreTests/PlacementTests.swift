import Foundation
import XCTest
@testable import MadoCore

final class PlacementTests: XCTestCase {
    func testBuiltInBindingsAndExactMatching() {
        let settings = PlacementSettings()
        let modifiers = Shortcut.control | Shortcut.option
        let defaults: [(LayoutKind, UInt32, String)] = [
            (.leftHalf, 123, "←"), (.rightHalf, 124, "→"), (.topHalf, 126, "↑"), (.bottomHalf, 125, "↓"),
            (.maximize, 46, "M"), (.center, 8, "C"),
            (.left60, 18, "1"), (.right40, 19, "2"), (.left40, 20, "3"), (.right60, 21, "4")
        ]
        XCTAssertEqual(settings.placements, LayoutKind.allCases.map(Placement.builtIn))
        XCTAssertEqual(settings.placements.filter { settings.shortcut(for: $0) != nil },
                       defaults.map { .builtIn($0.0) })
        for (kind, code, label) in defaults {
            let placement = Placement.builtIn(kind)
            XCTAssertEqual(settings.shortcut(for: placement),
                           Shortcut(keyCode: code, modifiers: modifiers, display: "⌃⌥" + label))
            XCTAssertEqual(settings.match(keyCode: code, modifiers: modifiers), placement)
            XCTAssertNil(settings.match(keyCode: code, modifiers: Shortcut.option))
            XCTAssertNil(settings.match(keyCode: code, modifiers: modifiers | Shortcut.shift))
        }
        XCTAssertNil(settings.validationError(launcher: .defaultShortcut))
    }

    func testCornersAndHalfRepeatsKeepTheirAnchoredEdges() {
        let screen = CGRect(x: -1200, y: -900, width: 1200, height: 900)
        assertCycle(.rightHalf, on: screen, [
            CGRect(x: -600, y: -900, width: 600, height: 900),
            CGRect(x: -800, y: -900, width: 800, height: 900),
            CGRect(x: -400, y: -900, width: 400, height: 900)
        ])
        assertCycle(.topHalf, on: screen, [
            CGRect(x: -1200, y: -450, width: 1200, height: 450),
            CGRect(x: -1200, y: -600, width: 1200, height: 600),
            CGRect(x: -1200, y: -300, width: 1200, height: 300)
        ])
        let corners: [(LayoutKind, CGFloat, CGFloat)] = [
            (.topLeft, -1200, -450), (.topRight, -600, -450),
            (.bottomLeft, -1200, -900), (.bottomRight, -600, -900)
        ]
        for (kind, x, y) in corners {
            let right = x == -600
            assertCycle(kind, on: screen, [
                CGRect(x: x, y: y, width: 600, height: 450),
                CGRect(x: right ? -800 : x, y: y, width: 800, height: 450),
                CGRect(x: right ? -400 : x, y: y, width: 400, height: 450)
            ])
        }
    }

    func testThirdsFollowDisplayOrientationAndCycleTowardTheOppositeEdge() {
        let landscape = CGRect(x: -1201, y: -800, width: 1201, height: 800)
        let left = CGRect(x: -1201, y: -800, width: 400, height: 800)
        let center = CGRect(x: -801, y: -800, width: 400, height: 800)
        let right = CGRect(x: -400, y: -800, width: 400, height: 800)
        assertCycle(.firstThird, on: landscape, [left, center, right])
        assertCycle(.centerThird, on: landscape, [center])
        assertCycle(.lastThird, on: landscape, [right, center, left])

        let portrait = CGRect(x: -800, y: -1200, width: 800, height: 1200)
        assertCycle(.firstThird, on: portrait, [
            CGRect(x: -800, y: -400, width: 800, height: 400),
            CGRect(x: -800, y: -800, width: 800, height: 400),
            CGRect(x: -800, y: -1200, width: 800, height: 400)
        ])
        let upper = CGRect(x: -800, y: -800, width: 800, height: 800)
        let lower = CGRect(x: -800, y: -1200, width: 800, height: 800)
        assertCycle(.firstTwoThirds, on: portrait, [upper, lower])
        assertCycle(.lastTwoThirds, on: portrait, [lower, upper])
    }

    func testResizeStepsRespectEdgesAndMinimumSize() {
        let screen = CGRect(x: -1000, y: -1200, width: 1000, height: 1200)
        let larger = Placement.builtIn(.larger)
        let smaller = Placement.builtIn(.smaller)
        let pinned = CGRect(x: -1000, y: -1200, width: 500, height: 1200)
        XCTAssertEqual(larger.frame(visibleFrame: screen, currentFrame: pinned),
                       CGRect(x: -1000, y: -1200, width: 530, height: 1200))
        XCTAssertEqual(smaller.frame(visibleFrame: screen, currentFrame: screen),
                       CGRect(x: -985, y: -1185, width: 970, height: 1170))
        let nearEdge = CGRect(x: -505, y: -399, width: 497, height: 392)
        XCTAssertEqual(larger.frame(visibleFrame: screen, currentFrame: nearEdge),
                       CGRect(x: -527, y: -422, width: 527, height: 422))
        let minimum = CGRect(x: -800, y: -800, width: 250, height: 300)
        XCTAssertEqual(smaller.frame(visibleFrame: screen, currentFrame: minimum, repeated: true), minimum)
    }

    func testPlacementGlyphsShowCornersThirdsAndRelativeSizes() {
        XCTAssertEqual(Placement.builtIn(.topRight).glyphRect, CGRect(x: 0.5, y: 0.5, width: 0.5, height: 0.5))
        XCTAssertEqual(Placement.builtIn(.firstThird).glyphRect, CGRect(x: 0, y: 0, width: 1.0 / 3, height: 1))
        let center = Placement.builtIn(.center).glyphRect
        XCTAssertTrue(Placement.builtIn(.larger).glyphRect.contains(center))
        XCTAssertTrue(center.contains(Placement.builtIn(.smaller).glyphRect))
    }

    private func assertCycle(_ kind: LayoutKind, on screen: CGRect, _ frames: [CGRect],
                             file: StaticString = #filePath, line: UInt = #line) {
        let placement = Placement.builtIn(kind)
        let first = frames[0]
        var current = placement.frame(visibleFrame: screen, currentFrame: frames.last!)
        XCTAssertEqual(current, first, kind.rawValue, file: file, line: line)
        for expected in Array(frames.dropFirst()) + [first] {
            current = placement.frame(visibleFrame: screen, currentFrame: current, repeated: true)
            XCTAssertEqual(current, expected, kind.rawValue, file: file, line: line)
        }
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

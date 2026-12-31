import XCTest
import CoreGraphics
@testable import MadoCore

final class MadoCoreTests: XCTestCase {
    let visible = CGRect(x: 0, y: 0, width: 1440, height: 875)

    func testHalvesAndMaximize() {
        let l = LayoutCalculator.frame(for: .leftHalf, visibleFrame: visible, currentFrame: .zero)
        let r = LayoutCalculator.frame(for: .rightHalf, visibleFrame: visible, currentFrame: .zero)
        XCTAssertEqual(l, CGRect(x: 0, y: 0, width: 720, height: 875))
        XCTAssertEqual(r, CGRect(x: 720, y: 0, width: 720, height: 875))
        XCTAssertEqual(LayoutCalculator.frame(for: .maximize, visibleFrame: visible, currentFrame: .zero), visible)
    }

    func testTopBottomAndNegativeCoordinates() {
        let screen = CGRect(x: -1080, y: -600, width: 1080, height: 1920)
        let top = LayoutCalculator.frame(for: .topHalf, visibleFrame: screen, currentFrame: .zero)
        let bottom = LayoutCalculator.frame(for: .bottomHalf, visibleFrame: screen, currentFrame: .zero)
        XCTAssertEqual(top, CGRect(x: -1080, y: 360, width: 1080, height: 960))
        XCTAssertEqual(bottom, CGRect(x: -1080, y: -600, width: 1080, height: 960))
        XCTAssertEqual(top.union(bottom), screen)
    }

    func testSixtyForty() {
        let left60 = LayoutCalculator.frame(for: .left60, visibleFrame: visible, currentFrame: .zero)
        let right60 = LayoutCalculator.frame(for: .right60, visibleFrame: visible, currentFrame: .zero)
        XCTAssertEqual(left60.width, 864)
        XCTAssertEqual(right60.width, 864)
        XCTAssertEqual(left60.minX, visible.minX)
        XCTAssertEqual(right60.maxX, visible.maxX)
    }

    func testCenterClampsOversizedWindow() {
        let huge = CGRect(x: 0, y: 0, width: 3000, height: 2000)
        let c = LayoutCalculator.frame(for: .center, visibleFrame: visible, currentFrame: huge)
        XCTAssertEqual(c, visible)
        let normal = CGRect(x: 10, y: 10, width: 500, height: 400)
        let cc = LayoutCalculator.frame(for: .center, visibleFrame: visible, currentFrame: normal)
        XCTAssertEqual(cc.size, CGSize(width: 500, height: 400))
        XCTAssertLessThanOrEqual(abs(cc.midX - visible.midX), 1)
        XCTAssertLessThanOrEqual(abs(cc.midY - visible.midY), 1)
    }

    func testOddDimensionsFillExactly() {
        let odd = CGRect(x: 0, y: 0, width: 1001, height: 701)
        let l = LayoutCalculator.frame(for: .leftHalf, visibleFrame: odd, currentFrame: .zero)
        let r = LayoutCalculator.frame(for: .rightHalf, visibleFrame: odd, currentFrame: .zero)
        XCTAssertEqual(l.union(r), odd)
        XCTAssertEqual(l.intersection(r).width, 0)
    }

    func testCoordinateRoundTrip() {
        let rect = CGRect(x: -1200, y: -300, width: 800, height: 600)
        let ax = CoordinateConverter.appKitToAX(rect, primaryHeight: 900)
        XCTAssertEqual(ax, CGRect(x: -1200, y: 600, width: 800, height: 600))
        XCTAssertEqual(CoordinateConverter.axToAppKit(ax, primaryHeight: 900), rect)
    }

    func testClamp() {
        let bounds = CGRect(x: 0, y: 0, width: 1000, height: 800)
        let r = CoordinateConverter.clamp(CGRect(x: 900, y: -50, width: 300, height: 200), into: bounds)
        XCTAssertEqual(r, CGRect(x: 700, y: 0, width: 300, height: 200))
        let big = CoordinateConverter.clamp(CGRect(x: -100, y: -100, width: 2000, height: 2000), into: bounds)
        XCTAssertEqual(big, bounds)
    }

    func testAdjacentDisplay() {
        let displays = [
            DisplayInfo(id: 1, name: "A", frame: CGRect(x: 0, y: 0, width: 1000, height: 800), visibleFrame: CGRect(x: 0, y: 0, width: 1000, height: 775)),
            DisplayInfo(id: 2, name: "B", frame: CGRect(x: 1000, y: 0, width: 1200, height: 900), visibleFrame: CGRect(x: 1000, y: 0, width: 1200, height: 875)),
        ]
        let current = CGRect(x: 0, y: 0, width: 500, height: 775)
        let next = LayoutCalculator.adjacentDisplayFrame(currentFrame: current, currentDisplayID: 1, displays: displays, direction: 1)
        XCTAssertEqual(next?.displayID, 2)
        XCTAssertEqual(next?.frame, CGRect(x: 1000, y: 0, width: 600, height: 871))
        let wrapped = LayoutCalculator.adjacentDisplayFrame(currentFrame: current, currentDisplayID: 1, displays: displays, direction: -1)
        XCTAssertEqual(wrapped?.displayID, 2)
        XCTAssertNil(LayoutCalculator.adjacentDisplayFrame(currentFrame: current, currentDisplayID: 1, displays: [displays[0]], direction: 1))
    }

    func testRestoreOnSameConfiguration() {
        let displays = [
            DisplayInfo(id: 1, name: "Built-in", frame: CGRect(x: 0, y: 0, width: 1440, height: 900), visibleFrame: CGRect(x: 0, y: 0, width: 1440, height: 875)),
            DisplayInfo(id: 2, name: "External", frame: CGRect(x: 1440, y: 100, width: 2560, height: 1440), visibleFrame: CGRect(x: 1440, y: 100, width: 2560, height: 1400)),
        ]
        let sw = SavedWindow(bundleID: "a", appName: "A", title: "t", ordinal: 0, displayID: 2, displayName: "External",
                             normalizedFrame: CGRect(x: 0.5, y: 0.25, width: 0.5, height: 0.5),
                             frame: CGRect(x: 2720, y: 460, width: 1280, height: 720))
        let target = RestorePlanner.plan(windows: [sw], displays: displays)[0]
        XCTAssertEqual(target.frame, CGRect(x: 2720, y: 460, width: 1280, height: 720))
        XCTAssertEqual(target.displayID, 2)
    }

    func testRestoreMissingDisplayNeverLeavesExistingScreens() {
        let display = DisplayInfo(id: 1, name: "Built-in", frame: CGRect(x: 0, y: 0, width: 1440, height: 900), visibleFrame: CGRect(x: 0, y: 0, width: 1440, height: 875))
        let sw = SavedWindow(bundleID: "a", appName: "A", title: "t", ordinal: 0, displayID: 99, displayName: "Gone",
                             normalizedFrame: CGRect(x: 1.0, y: 0.9, width: 0.5, height: 0.5),
                             frame: CGRect(x: 5000, y: 2000, width: 1280, height: 720))
        let target = RestorePlanner.plan(windows: [sw], displays: [display])[0]
        XCTAssertTrue(display.visibleFrame.contains(target.frame))
        XCTAssertEqual(target.displayID, 1)
    }

    func testRestoreMatchesDisplayByNameWhenIDChanges() {
        let displays = [DisplayInfo(id: 7, name: "External", frame: CGRect(x: 0, y: 0, width: 2000, height: 1000), visibleFrame: CGRect(x: 0, y: 0, width: 2000, height: 975))]
        let sw = SavedWindow(bundleID: "a", appName: "A", title: "t", ordinal: 0, displayID: 2, displayName: "External",
                             normalizedFrame: CGRect(x: 0.25, y: 0.5, width: 0.5, height: 0.25), frame: .zero)
        let target = RestorePlanner.plan(windows: [sw], displays: displays)[0]
        XCTAssertEqual(target.frame, CGRect(x: 500, y: 500, width: 1000, height: 250))
        XCTAssertEqual(target.displayID, 7)
    }

    func testMatcherDoesNotSwapSameAppWindows() {
        let saved = [
            SavedWindow(bundleID: "e", appName: "E", title: "A", ordinal: 0, displayID: 1, displayName: "", normalizedFrame: .zero, frame: .zero),
            SavedWindow(bundleID: "e", appName: "E", title: "B", ordinal: 1, displayID: 1, displayName: "", normalizedFrame: .zero, frame: .zero),
            SavedWindow(bundleID: "e", appName: "E", title: "C", ordinal: 2, displayID: 1, displayName: "", normalizedFrame: .zero, frame: .zero),
        ]
        let cands = [
            WindowCandidate(bundleID: "e", appName: "E", title: "B", ordinal: 0),
            WindowCandidate(bundleID: "e", appName: "E", title: "C", ordinal: 1),
            WindowCandidate(bundleID: "e", appName: "E", title: "A", ordinal: 2),
        ]
        let m = WindowMatcher.match(saved: saved, candidates: cands)
        XCTAssertEqual(m, [WindowMatch(savedIndex: 0, candidateIndex: 2), WindowMatch(savedIndex: 1, candidateIndex: 0), WindowMatch(savedIndex: 2, candidateIndex: 1)])
    }

    func testMatcherSkipsClosedOrRenamedDocuments() {
        let saved = [SavedWindow(bundleID: "e", appName: "E", title: "Old", ordinal: 1, displayID: 1, displayName: "", normalizedFrame: .zero, frame: .zero)]
        let cands = [
            WindowCandidate(bundleID: "e", appName: "E", title: "X", ordinal: 0),
            WindowCandidate(bundleID: "e", appName: "E", title: "New", ordinal: 1),
            WindowCandidate(bundleID: "other", appName: "O", title: "Old", ordinal: 0),
        ]
        XCTAssertTrue(WindowMatcher.match(saved: saved, candidates: cands).isEmpty)
        let duplicate = WindowCandidate(bundleID: "e", appName: "E", title: "Old", ordinal: 0)
        XCTAssertTrue(WindowMatcher.match(saved: saved, candidates: [duplicate, duplicate]).isEmpty)
        XCTAssertTrue(WindowMatcher.match(saved: saved + saved, candidates: [duplicate]).isEmpty)
    }

    func testSixtyFortyHasNoGapOrOverlapOnExternalDisplays() {
        for width in [1313, 1440, 2560, 3841] {
            let area = CGRect(x: -width, y: -380, width: width, height: 963)
            for (left, right) in [(LayoutKind.left60, LayoutKind.right40), (.left40, .right60)] {
                let a = LayoutCalculator.frame(for: left, visibleFrame: area, currentFrame: .zero)
                let b = LayoutCalculator.frame(for: right, visibleFrame: area, currentFrame: .zero)
                XCTAssertEqual(a.maxX, b.minX)
                XCTAssertEqual(a.union(b), area)
            }
        }
    }

    func testUndoHistoryLimitAndOrder() {
        var h = UndoHistory(limit: 2)
        let id = WindowIdentity(pid: 1, title: "t", ordinal: 0)
        h.push(UndoRecord(title: "1", changes: [FrameChange(identity: id, frame: .zero)]))
        h.push(UndoRecord(title: "2", changes: [FrameChange(identity: id, frame: .zero)]))
        h.push(UndoRecord(title: "3", changes: [FrameChange(identity: id, frame: .zero)]))
        XCTAssertEqual(h.pop()?.title, "3")
        XCTAssertEqual(h.pop()?.title, "2")
        XCTAssertNil(h.pop())
    }

    func testShortcutReservedAndValidation() {
        XCTAssertFalse(Shortcut(keyCode: 48, modifiers: Shortcut.option, display: "⌥⇥").conflictsWithReserved)
        XCTAssertFalse(Shortcut(keyCode: 40, modifiers: Shortcut.option, display: "⌥K").conflictsWithReserved)
        XCTAssertTrue(Shortcut(keyCode: 48, modifiers: Shortcut.control, display: "⌃⇥").conflictsWithReserved)
        for key in UInt32(123)...126 {
            XCTAssertTrue(Shortcut(keyCode: key, modifiers: Shortcut.control | Shortcut.cmd, display: "").conflictsWithReserved)
        }
        XCTAssertFalse(Shortcut(keyCode: 40, modifiers: 0, display: "K").hasModifier)
        XCTAssertEqual(Shortcut.displayString(modifiers: Shortcut.control | Shortcut.option | Shortcut.shift | Shortcut.cmd, key: "K"), "⌃⌥⇧⌘K")
    }

    func testFocusDimRegions() {
        let screen = CGRect(x: 0, y: 0, width: 1000, height: 800)
        let target = CGRect(x: 200, y: 100, width: 400, height: 500)
        let regions = FocusRegionCalculator.dimRegions(around: target, in: screen)
        XCTAssertEqual(regions.count, 4)
        XCTAssertEqual(regions.reduce(CGFloat(0)) { $0 + $1.width * $1.height }, screen.width * screen.height - target.width * target.height)
        XCTAssertFalse(regions.contains { $0.intersection(target).width > 0 && $0.intersection(target).height > 0 })
        XCTAssertTrue(regions.allSatisfy { screen.contains($0) })
        // 対象が画面外・画面全体
        XCTAssertEqual(FocusRegionCalculator.dimRegions(around: CGRect(x: 5000, y: 5000, width: 100, height: 100), in: screen), [screen])
        XCTAssertTrue(FocusRegionCalculator.dimRegions(around: screen, in: screen).isEmpty)
        // 負座標の画面
        let neg = CGRect(x: -1080, y: -400, width: 1080, height: 1920)
        let t2 = CGRect(x: -1080, y: 0, width: 540, height: 1520)
        let r2 = FocusRegionCalculator.dimRegions(around: t2, in: neg)
        XCTAssertEqual(r2.reduce(CGFloat(0)) { $0 + $1.width * $1.height }, neg.width * neg.height - t2.width * t2.height)
    }

    func testSelfTestPasses() {
        let result = SelfTest.run()
        XCTAssertTrue(result.ok, result.lines.joined(separator: "\n"))
    }
}

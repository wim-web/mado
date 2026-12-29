import XCTest
@testable import MadoCore

final class SwitcherSelectionTests: XCTestCase {
    private func window(_ pid: Int32, x: CGFloat = 0) -> SwitcherWindowBounds {
        SwitcherWindowBounds(pid: pid, frame: CGRect(x: x, y: 10, width: 200, height: 100))
    }

    func testPreviousWindowOfFocusedAppBeatsAlphabeticallyFirstAndOtherDisplay() {
        let current = window(10), previous = window(10, x: 20)
        let older = window(20), remote = window(30, x: -300)
        XCTAssertEqual(SwitcherWindowBounds.initialIndex(
            in: [older, current, previous, remote], frontToBack: [current, remote, previous, older],
            focusedIndex: 1, preferredScreen: CGRect(x: 0, y: 0, width: 800, height: 600)
        ), 2)
    }

    func testNoVisibleAlternateKeepsFocusedWindow() {
        let current = window(10), offSpace = window(20)
        XCTAssertEqual(SwitcherWindowBounds.initialIndex(
            in: [offSpace, current, nil], frontToBack: [current], focusedIndex: 1, preferredScreen: nil
        ), 1)
    }

    func testTwoMaximizedWindowsOfOneAppSelectsTheOther() {
        let maximized = window(10), other = window(20)
        XCTAssertEqual(SwitcherWindowBounds.initialIndex(
            in: [maximized, other, maximized], frontToBack: [maximized, maximized, other],
            focusedIndex: 2, preferredScreen: nil
        ), 0)
        XCTAssertEqual(SwitcherWindowBounds.initialIndex(
            in: [maximized, other, maximized], frontToBack: [maximized, other, maximized],
            focusedIndex: 2, preferredScreen: nil
        ), 1)
    }

    func testThreeIdenticalFramesStillSelectADifferentWindow() {
        let bounds = window(10)
        let candidates = [bounds, bounds, bounds]
        let index = SwitcherWindowBounds.initialIndex(
            in: candidates, frontToBack: candidates, focusedIndex: 0, preferredScreen: nil
        )
        XCTAssertTrue(index == 1 || index == 2)
    }

    func testSkipsAmbiguousAndIneligibleWindows() {
        let current = window(10), duplicate = window(20), ineligible = window(30), other = window(40)
        XCTAssertEqual(SwitcherWindowBounds.initialIndex(
            in: [nil, duplicate, current, duplicate, other], frontToBack: [current, ineligible, duplicate, other],
            focusedIndex: 2, preferredScreen: nil
        ), 4)
    }
}

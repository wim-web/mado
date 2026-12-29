import XCTest
@testable import MadoCore

final class WindowCycleTests: XCTestCase {
    func testRapidTapPicksNextWindowWithoutPresentingAndConsumesSelection() {
        var cycle = WindowCycle<String>()
        cycle.begin(.forward)
        XCTAssertNil(cycle.load(targets: ["current", "previous", "older"], focusedIndex: 0))

        XCTAssertEqual(cycle.selection?.target, "previous")
        XCTAssertEqual(cycle.selection?.isPresented, false)
        XCTAssertEqual(cycle.release(), "previous")
        XCTAssertNil(cycle.release())
    }

    func testHeldCycleRepeatsReversesAndWraps() {
        var cycle = WindowCycle<String>()
        cycle.begin(.forward)
        XCTAssertNil(cycle.load(targets: ["current", "previous", "older"], focusedIndex: 0))
        cycle.present()

        XCTAssertEqual(cycle.selection?.isPresented, true)
        cycle.step(.forward)
        XCTAssertEqual(cycle.selection?.target, "older")
        cycle.step(.forward)
        XCTAssertEqual(cycle.selection?.target, "current")
        cycle.step(.backward)
        XCTAssertEqual(cycle.selection?.target, "older")
        XCTAssertEqual(cycle.release(), "older")
    }

    func testReverseStartsAtLastWindowAndEscapeDoesNotCommit() {
        var cycle = WindowCycle<String>()
        cycle.begin(.backward)
        XCTAssertNil(cycle.load(targets: ["current", "previous", "older"], focusedIndex: 0))
        XCTAssertEqual(cycle.selection?.target, "older")
        cycle.present()
        cycle.cancel()

        XCTAssertNil(cycle.selection)
        XCTAssertNil(cycle.release())
        cycle.step(.forward)
        XCTAssertNil(cycle.selection)
    }

    func testFirstPressSelectsTopWindowWhenFocusIsOutsideSnapshot() {
        var cycle = WindowCycle<String>()
        cycle.begin(.forward)
        XCTAssertNil(cycle.load(targets: ["front", "back"], focusedIndex: nil))
        XCTAssertEqual(cycle.release(), "front")
        cycle.begin(.backward)
        XCTAssertNil(cycle.load(targets: ["front", "back"], focusedIndex: nil))
        XCTAssertEqual(cycle.release(), "back")
    }

    func testHeldFocusedSingletonStaysSelectedAndPresentsWithoutCommitting() {
        var cycle = WindowCycle<String>()
        cycle.begin(.forward)
        XCTAssertNil(cycle.load(targets: ["current"], focusedIndex: 0))
        XCTAssertTrue(cycle.isHolding)
        XCTAssertEqual(cycle.selection?.target, "current")
        cycle.present()
        cycle.step(.backward)
        XCTAssertEqual(cycle.selection?.target, "current")
        XCTAssertEqual(cycle.selection?.isPresented, true)
        XCTAssertNil(cycle.release())
        XCTAssertFalse(cycle.isActive)
    }

    func testEscapeDismissesPresentedFocusedSingleton() {
        var cycle = WindowCycle<String>()
        cycle.begin(.forward)
        XCTAssertNil(cycle.load(targets: ["current"], focusedIndex: 0))
        cycle.present()
        XCTAssertEqual(cycle.selection?.isPresented, true)
        cycle.cancel()
        XCTAssertNil(cycle.selection)
        XCTAssertFalse(cycle.isActive)
        XCTAssertNil(cycle.release())
    }

    func testFocusedSingletonDoesNotCommitWhenReleasedBeforeLoading() {
        var cycle = WindowCycle<String>()
        cycle.begin(.forward)
        XCTAssertNil(cycle.release())
        XCTAssertNil(cycle.load(targets: ["current"], focusedIndex: 0))
        XCTAssertFalse(cycle.isActive)
    }

    func testUnfocusedSingletonCommitsInEitherReleaseOrder() {
        var cycle = WindowCycle<String>()
        cycle.begin(.forward)
        XCTAssertNil(cycle.load(targets: ["other"], focusedIndex: nil))
        XCTAssertEqual(cycle.release(), "other")

        cycle.begin(.forward)
        XCTAssertNil(cycle.release())
        XCTAssertEqual(cycle.load(targets: ["other"], focusedIndex: nil), "other")
        XCTAssertFalse(cycle.isActive)
    }

    func testEmptySnapshotCancelsWhileHolding() {
        var cycle = WindowCycle<String>()
        cycle.begin(.forward)
        XCTAssertNil(cycle.load(targets: [], focusedIndex: nil))
        XCTAssertFalse(cycle.isActive)
        XCTAssertNil(cycle.release())
    }

    func testReleaseQueuesCommitAfterOrderedCommandsWhileSnapshotLoads() {
        var cycle = WindowCycle<String>()
        cycle.begin(.forward)
        cycle.step(.forward)
        cycle.step(.backward)
        cycle.step(.forward)

        XCTAssertTrue(cycle.isHolding)
        XCTAssertNil(cycle.selection)
        XCTAssertNil(cycle.release())
        XCTAssertFalse(cycle.isHolding)
        XCTAssertTrue(cycle.isActive)
        cycle.step(.forward)

        XCTAssertEqual(cycle.load(targets: ["current", "previous", "older"], focusedIndex: 0), "older")
        XCTAssertFalse(cycle.isActive)
        XCTAssertNil(cycle.release())
    }

    func testEscapeDuringLoadingDiscardsQueuedCommandsAndCompletedSnapshot() {
        var cycle = WindowCycle<String>()
        cycle.begin(.forward)
        cycle.step(.backward)
        cycle.cancel()

        XCTAssertNil(cycle.load(targets: ["current", "previous", "older"], focusedIndex: 0))
        XCTAssertNil(cycle.release())
        XCTAssertFalse(cycle.isActive)

        cycle.begin(.forward)
        XCTAssertNil(cycle.load(targets: ["current", "previous", "older"], focusedIndex: 0))
        XCTAssertEqual(cycle.selection?.target, "previous")
    }

    func testCancelAfterReleaseDiscardsACommitWaitingForTheSnapshot() {
        var cycle = WindowCycle<String>()
        cycle.begin(.forward)
        XCTAssertNil(cycle.release())
        cycle.cancel()

        XCTAssertNil(cycle.load(targets: ["current", "previous", "older"], focusedIndex: 0))
        XCTAssertFalse(cycle.isActive)
    }

    func testVisibleSameAppWindowsRemainDistinctAndUseFrontToBackOrder() {
        let coincident = bounds(pid: 1, x: 4)
        let otherApp = bounds(pid: 2, x: 18)
        let hiddenSpace = bounds(pid: 1, x: 33)
        let otherDisplay = bounds(pid: 3, x: 210)
        let candidates = [
            WindowCycleCandidate(bounds: coincident, accessibilityOrder: 2),
            WindowCycleCandidate(bounds: otherApp),
            WindowCycleCandidate(bounds: coincident, accessibilityOrder: 1),
            WindowCycleCandidate(bounds: coincident, accessibilityOrder: 0),
            WindowCycleCandidate(bounds: hiddenSpace),
            WindowCycleCandidate(bounds: otherDisplay)
        ]
        let stack = [coincident, otherApp, coincident, coincident, otherDisplay]

        XCTAssertEqual(WindowCycleCandidate.orderedIndices(in: candidates, frontToBack: stack,
                                                            focusedIndex: 0, display: display), [0, 1, 3, 2])
    }

    func testAmbiguousOffSpaceTwinIsNeverSelectedByBoundsAlone() {
        let coincident = bounds(pid: 1, x: 4)
        let certain = bounds(pid: 2, x: 18)
        let candidates = [coincident, coincident, certain].map { WindowCycleCandidate(bounds: $0) }
        let stack = [coincident, certain]

        XCTAssertEqual(WindowCycleCandidate.orderedIndices(in: candidates, frontToBack: stack,
                                                            focusedIndex: 1, display: display), [1, 2])
        XCTAssertEqual(WindowCycleCandidate.orderedIndices(in: candidates, frontToBack: stack,
                                                            focusedIndex: 2, display: display), [2])
    }

    func testOnlyWindowsOnThePointerDisplayAreCandidates() {
        let upperDisplay = display.offsetBy(dx: -40, dy: display.height)
        let upperWindow = SwitcherWindowBounds(pid: 1, frame: upperDisplay.insetBy(dx: 20, dy: 20))
        let front = bounds(pid: 2, x: 8)
        let back = bounds(pid: 3, x: 24)
        let candidates = [back, upperWindow, front].map { WindowCycleCandidate(bounds: $0) }
        let stack = [front, upperWindow, back]

        XCTAssertEqual(WindowCycleCandidate.orderedIndices(in: candidates, frontToBack: stack,
                                                            focusedIndex: 1, display: upperDisplay), [1])
        let emptyDisplay = display.offsetBy(dx: display.width, dy: 0)
        XCTAssertEqual(WindowCycleCandidate.orderedIndices(in: candidates, frontToBack: stack,
                                                            focusedIndex: 1, display: emptyDisplay), [])
        XCTAssertEqual(WindowCycleCandidate.orderedIndices(in: candidates, frontToBack: stack,
                                                            focusedIndex: 2, display: upperDisplay), [1])
        XCTAssertEqual(WindowCycleCandidate.orderedIndices(in: candidates, frontToBack: stack,
                                                            focusedIndex: 1, display: display), [2, 0])
    }

    func testWindowMustOverlapTheDisplayBeyondItsEdge() {
        let touches = bounds(pid: 1, x: display.maxX)
        let straddles = bounds(pid: 2, x: display.maxX - 1)
        let candidates = [touches, straddles].map { WindowCycleCandidate(bounds: $0) }

        XCTAssertEqual(WindowCycleCandidate.orderedIndices(in: candidates, frontToBack: [touches, straddles],
                                                            focusedIndex: 1, display: display), [1])
    }

    private let display = CGRect(x: 0, y: 0, width: 200, height: 200)

    private func bounds(pid: Int32, x: CGFloat) -> SwitcherWindowBounds {
        SwitcherWindowBounds(pid: pid, frame: CGRect(x: x, y: 20, width: 60, height: 50))
    }
}

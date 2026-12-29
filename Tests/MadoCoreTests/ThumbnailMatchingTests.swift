import XCTest
@testable import MadoCore

final class ThumbnailMatchingTests: XCTestCase {
    func testRejectsReplacementWindowsAndStaleBoundsDuringContentLookup() {
        var sources = ThumbnailMatching.Sources()
        let frame = CGRect(x: -500, y: 30, width: 480, height: 720)
        sources.insert(id: 91, pid: 12, frame: frame)

        XCTAssertTrue(sources.contains(id: 91, pid: 12, frame: frame))
        XCTAssertFalse(sources.contains(id: 92, pid: 12, frame: frame))
        XCTAssertFalse(sources.contains(id: 91, pid: 13, frame: frame))
        XCTAssertFalse(sources.contains(id: 91, pid: 12, frame: frame.offsetBy(dx: 20, dy: 0)))
    }

    func testMatchesFullFrameInTopLeftCoordinatesAndExactProcess() {
        let appKitFrame = CGRect(x: -280, y: 1020, width: 180, height: 120)
        let topLeftFrame = CGRect(x: -280, y: -240, width: 180, height: 120)
        let candidates = [window(frame: appKitFrame, title: "Document")]
        let sources = [
            window(pid: 22, frame: topLeftFrame, title: "Document"),
            window(frame: appKitFrame, title: "Document"),
            window(frame: topLeftFrame.offsetBy(dx: 20, dy: 0), title: "Document"),
            window(frame: topLeftFrame.offsetBy(dx: 0, dy: 20), title: "Document"),
            window(frame: topLeftFrame, title: "Document")
        ]

        XCTAssertEqual(match(candidates, sources), [0: 4])
    }

    func testUsesTitlesToMatchCoincidentWindowsIndependentlyOfOrder() {
        let candidates = [appKit("First"), appKit("Second")]
        let sources = [topLeft("Second"), topLeft("First")]

        XCTAssertEqual(match(candidates, sources), [0: 1, 1: 0])
    }

    func testRefusesAmbiguousTitlesOnEitherSide() {
        XCTAssertEqual(match([appKit("Same")], [topLeft("Same"), topLeft("Same")]), [:])
        XCTAssertEqual(match([appKit("Same"), appKit("Same")], [topLeft("Same")]), [:])
        XCTAssertEqual(match([appKit("Same"), appKit("Same")], [topLeft("Same"), topLeft("Same")]), [:])
    }

    func testAllowsMissingTitlesOnlyWhenThePairIsUniqueAtThoseBounds() {
        XCTAssertEqual(match([appKit("Document")], [topLeft(nil)]), [0: 0])
        XCTAssertEqual(match([appKit("")], [topLeft("Document")]), [0: 0])
        XCTAssertEqual(match([appKit(nil)], [topLeft(nil)]), [0: 0])
        XCTAssertEqual(match([appKit("Document")], [topLeft(nil), topLeft("Unrelated")]), [:])
        XCTAssertEqual(match([appKit("Document"), appKit("Unrelated")], [topLeft(nil)]), [:])
    }

    func testRefusesConflictingTitlesEvenWhenBoundsAreUnique() {
        XCTAssertEqual(match([appKit("Document")], [topLeft("Another document")]), [:])
    }

    private func match(_ candidates: [ThumbnailMatching.Window],
                       _ sources: [ThumbnailMatching.Window]) -> [Int: Int] {
        ThumbnailMatching.matchedIndices(for: candidates, in: sources, primaryHeight: 900)
    }

    private func appKit(_ title: String?) -> ThumbnailMatching.Window {
        window(frame: CGRect(x: 30, y: 580, width: 220, height: 180), title: title)
    }

    private func topLeft(_ title: String?) -> ThumbnailMatching.Window {
        window(frame: CGRect(x: 30, y: 140, width: 220, height: 180), title: title)
    }

    private func window(pid: Int32 = 11, frame: CGRect, title: String?) -> ThumbnailMatching.Window {
        ThumbnailMatching.Window(pid: pid, frame: frame, title: title)
    }
}

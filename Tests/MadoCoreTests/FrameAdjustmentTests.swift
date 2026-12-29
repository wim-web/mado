import XCTest
@testable import MadoCore

final class FrameAdjustmentTests: XCTestCase {
    private let target = CGRect(x: 0, y: 0, width: 756, height: 948)
    private let start = CGRect(x: 90, y: 160, width: 450, height: 292)

    func testDelayedWritesDoNotCancelOneAnother() throws {
        var frame = start
        var pending: FrameAdjustment.Step?
        var ticks = 0
        try FrameAdjustment.apply(target: target, read: { frame }, write: {
            pending = $0
            ticks = 3
            return true
        }, pause: {
            ticks -= 1
            guard ticks == 0 else { return }
            switch pending {
            case .position:
                frame.origin = CGPoint(x: target.minX, y: target.maxY - frame.height)
            case .size:
                frame = CGRect(x: frame.minX, y: frame.maxY - target.height, width: target.width, height: target.height)
            case nil: break
            }
        })
        XCTAssertEqual(frame, target)
    }

    func testTerminalGridAndPostResizePositionCorrection() throws {
        var frame = start
        try FrameAdjustment.apply(target: target, read: { frame }, write: {
            switch $0 {
            case .position: frame.origin = CGPoint(x: target.minX, y: target.maxY - frame.height)
            case .size: frame.size = CGSize(width: target.width, height: target.height - 14)
            }
            return true
        }, pause: {})
        XCTAssertEqual(frame, CGRect(x: 0, y: 14, width: 756, height: 934))
    }

    func testMissingRejectedAndIgnoredWritesFail() {
        for failure in [FrameAdjustment.Failure.closed, .rejected, .incomplete] {
            XCTAssertThrowsError(try FrameAdjustment.apply(
                target: target, read: { failure == .closed ? nil : self.start },
                write: { _ in failure != .rejected }, pause: {}
            )) { XCTAssertEqual($0 as? FrameAdjustment.Failure, failure) }
        }
    }
}

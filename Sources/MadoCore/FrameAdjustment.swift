import Foundation

public enum FrameAdjustment {
    public enum Step { case position, size }
    public enum Failure: Error { case closed, rejected, incomplete }

    public static func apply(
        target: CGRect, read: () -> CGRect?, write: (Step) -> Bool,
        pause: () -> Void = { Thread.sleep(forTimeInterval: 0.02) }
    ) throws {
        guard var frame = read() else { throw Failure.closed }
        let initial = frame

        func positioned(_ frame: CGRect) -> Bool {
            abs(frame.minX - target.minX) <= 1 && abs(frame.maxY - target.maxY) <= 1
        }
        func sized(_ frame: CGRect) -> Bool {
            abs(frame.width - target.width) <= 1 && abs(frame.height - target.height) <= 1
        }
        // AX reports a successful write before an animated window reaches its destination.
        func perform(_ step: Step, until matches: (CGRect) -> Bool) throws {
            guard write(step) else { throw Failure.rejected }
            let start = frame
            var stable = 0
            for attempt in 0...30 {
                if attempt > 0 { pause() }
                guard let next = read() else { throw Failure.closed }
                stable = next == frame && next != start ? stable + 1 : 0
                frame = next
                if matches(frame) || stable >= 5 { return }
            }
        }

        if !positioned(frame) { try perform(.position, until: positioned) }
        if !sized(frame) { try perform(.size, until: sized) }
        if !positioned(frame) { try perform(.position, until: positioned) }
        func dimension(_ actual: CGFloat, _ requested: CGFloat, _ prior: CGFloat) -> Bool {
            abs(actual - requested) <= 1 || (actual != prior && actual >= requested - 20)
        }
        guard abs(frame.minX - target.minX) <= 6, abs(frame.maxY - target.maxY) <= 6,
              dimension(frame.width, target.width, initial.width),
              dimension(frame.height, target.height, initial.height) else { throw Failure.incomplete }
    }
}

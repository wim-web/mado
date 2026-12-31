import Foundation

/// The first press always uses the assigned placement. These steps start at the second press.
public enum PlacementStep: Codable, Hashable, Sendable {
    case oneThird, twoThirds
    case percent(Int)
    case placement(String)

    public func resolve(for source: Placement, in settings: PlacementSettings) -> Placement? {
        guard case .placement(let id) = self else { return nil }
        return settings.placements.first { $0.id == id && $0.id != source.id }
    }

    public func frame(for source: Placement, in settings: PlacementSettings, visibleFrame: CGRect, currentFrame: CGRect) -> CGRect? {
        let numerator, denominator: CGFloat
        switch self {
        case .oneThird: (numerator, denominator) = (1, 3)
        case .twoThirds: (numerator, denominator) = (2, 3)
        case .percent(let value):
            guard (1...100).contains(value) else { return nil }
            (numerator, denominator) = (CGFloat(value), 100)
        case .placement:
            return resolve(for: source, in: settings)?.baseFrame(visibleFrame: visibleFrame, currentFrame: currentFrame)
        }
        guard let axis = source.repeatAxis else { return nil }
        var frame = source.baseFrame(visibleFrame: visibleFrame, currentFrame: currentFrame)
        switch axis {
        case .left, .right:
            frame.size.width = min(visibleFrame.width, max(120, floor(visibleFrame.width * numerator / denominator)))
            if axis == .right { frame.origin.x = visibleFrame.maxX - frame.width }
        case .top, .bottom:
            frame.size.height = min(visibleFrame.height, max(80, floor(visibleFrame.height * numerator / denominator)))
            if axis == .top { frame.origin.y = visibleFrame.maxY - frame.height }
        }
        return frame
    }
}

public extension Placement {
    enum RepeatAxis { case left, right, top, bottom }

    var repeatAxis: RepeatAxis? {
        guard case .builtIn(let kind) = self else { return nil }
        switch kind {
        case .leftHalf, .left40, .left60, .topLeft, .bottomLeft: return .left
        case .rightHalf, .right40, .right60, .topRight, .bottomRight: return .right
        case .topHalf: return .top
        case .bottomHalf: return .bottom
        default: return nil
        }
    }

    var defaultSteps: [PlacementStep] {
        guard case .builtIn(let kind) = self else { return [] }
        switch kind {
        case .leftHalf, .rightHalf, .topHalf, .bottomHalf, .topLeft, .topRight, .bottomLeft, .bottomRight:
            return [.twoThirds, .oneThird]
        case .firstThird:
            return [.placement(LayoutKind.centerThird.rawValue), .placement(LayoutKind.lastThird.rawValue)]
        case .lastThird:
            return [.placement(LayoutKind.centerThird.rawValue), .placement(LayoutKind.firstThird.rawValue)]
        case .firstTwoThirds: return [.placement(LayoutKind.lastTwoThirds.rawValue)]
        case .lastTwoThirds: return [.placement(LayoutKind.firstTwoThirds.rawValue)]
        default: return []
        }
    }
}

public enum PlacementInterval: Int, Codable, CaseIterable, Sendable {
    case unlimited = 0, ms300 = 300, ms500 = 500, ms800 = 800, second = 1000, ms1500 = 1500, seconds2 = 2000, seconds3 = 3000

    public static let key = "placementRepeatInterval"
    public var title: String {
        guard self != .unlimited else { return "時間制限なし" }
        return String(format: "%g 秒以内", Double(rawValue) / 1000)
    }
}

public extension PlacementSettings {
    func nextPlacement<Window: Equatable>(
        for placement: Placement, window: Window, visibleFrame: CGRect, currentFrame: CGRect,
        previous: LastPlacement<Window>?, time: TimeInterval, defaults: UserDefaults = .standard
    ) -> (index: Int, frame: CGRect) {
        let interval = PlacementInterval(rawValue: defaults.integer(forKey: PlacementInterval.key)) ?? .unlimited
        let sequence = Self.repeatResizeEnabled(defaults: defaults) ? steps(for: placement) : []
        let index = previous?.nextIndex(id: placement.id, window: window, frame: currentFrame, time: time,
                                        interval: interval, count: sequence.count + 1) ?? 0
        if index > 0, let target = sequence[index - 1].frame(for: placement, in: self, visibleFrame: visibleFrame,
                                                             currentFrame: currentFrame) {
            return (index, target)
        }
        return (0, placement.baseFrame(visibleFrame: visibleFrame, currentFrame: currentFrame))
    }
}

public struct LastPlacement<Window: Equatable> {
    private let id: String
    private let window: Window
    private let frame: CGRect
    private let time: TimeInterval
    private let index: Int

    public init(id: String, window: Window, frame: CGRect, time: TimeInterval, index: Int) {
        self.id = id
        self.window = window
        self.frame = frame
        self.time = time
        self.index = index
    }

    public func nextIndex(id: String, window: Window, frame: CGRect, time: TimeInterval,
                          interval: PlacementInterval, count: Int) -> Int {
        guard count > 1, self.id == id, self.window == window, time >= self.time,
              interval == .unlimited || time <= self.time + Double(interval.rawValue) / 1000,
              abs(self.frame.minX - frame.minX) <= 2, abs(self.frame.minY - frame.minY) <= 2,
              abs(self.frame.width - frame.width) <= 2, abs(self.frame.height - frame.height) <= 2
        else { return 0 }
        guard (0..<count).contains(index) else { return 0 }
        return (index + 1) % count
    }
}

import Foundation

public struct WindowCycle<Target> {
    public enum Direction {
        case forward, backward
    }

    public struct Selection {
        public let targets: [Target]
        public fileprivate(set) var index: Int
        public fileprivate(set) var isPresented = false
        fileprivate let focusedIndex: Int?

        public var target: Target { targets[index] }

        fileprivate var commitTarget: Target? {
            targets.count == 1 && focusedIndex == index ? nil : target
        }

        fileprivate mutating func step(_ direction: Direction) {
            let offset = direction == .forward ? 1 : targets.count - 1
            index = (index + offset) % targets.count
        }
    }

    private enum Phase {
        case idle
        case loading([Direction])
        case released([Direction])
        case holding(Selection)
    }

    private var phase = Phase.idle

    public var isActive: Bool {
        if case .idle = phase { return false }
        return true
    }

    public var isHolding: Bool {
        switch phase {
        case .loading, .holding: return true
        case .idle, .released: return false
        }
    }

    public var selection: Selection? {
        if case .holding(let selection) = phase { return selection }
        return nil
    }

    public init() {}

    public mutating func begin(_ direction: Direction) {
        guard !isActive else { return }
        phase = .loading([direction])
    }

    public mutating func load(targets: [Target], focusedIndex: Int?) -> Target? {
        let directions: [Direction]
        let released: Bool
        switch phase {
        case .loading(let commands): (directions, released) = (commands, false)
        case .released(let commands): (directions, released) = (commands, true)
        case .idle, .holding: return nil
        }
        guard let first = directions.first, !targets.isEmpty else {
            cancel()
            return nil
        }

        let focus = focusedIndex.flatMap { targets.indices.contains($0) ? $0 : nil }
        let initialIndex = focus ?? (first == .forward ? targets.count - 1 : 0)
        var selection = Selection(targets: targets, index: initialIndex, focusedIndex: focus)
        for direction in directions {
            selection.step(direction)
        }
        phase = released ? .idle : .holding(selection)
        return released ? selection.commitTarget : nil
    }

    public mutating func step(_ direction: Direction) {
        switch phase {
        case .loading(var commands):
            commands.append(direction)
            phase = .loading(commands)
        case .holding(var selection):
            selection.step(direction)
            phase = .holding(selection)
        case .idle, .released:
            break
        }
    }

    public mutating func present() {
        guard case .holding(var selection) = phase else { return }
        selection.isPresented = true
        phase = .holding(selection)
    }

    public mutating func release() -> Target? {
        switch phase {
        case .loading(let commands):
            phase = .released(commands)
            return nil
        case .holding(let selection):
            cancel()
            return selection.commitTarget
        case .idle, .released:
            return nil
        }
    }

    public mutating func cancel() {
        phase = .idle
    }
}

public struct WindowCycleCandidate {
    public let bounds: SwitcherWindowBounds
    public let accessibilityOrder: Int

    public init(bounds: SwitcherWindowBounds, accessibilityOrder: Int = 0) {
        self.bounds = bounds
        self.accessibilityOrder = accessibilityOrder
    }

    public static func orderedIndices(in candidates: [Self], frontToBack: [SwitcherWindowBounds],
                                      focusedIndex: Int?, display: CGRect) -> [Int] {
        let visibleStack = frontToBack.filter {
            let overlap = $0.frame.intersection(display)
            return !overlap.isNull && overlap.width > 0 && overlap.height > 0
        }
        let visibleCounts = visibleStack.reduce(into: [SwitcherWindowBounds: Int]()) { $0[$1, default: 0] += 1 }
        let byBounds = Dictionary(grouping: candidates.indices, by: { candidates[$0].bounds })
        var matches = [SwitcherWindowBounds: ArraySlice<Int>]()
        for (bounds, indices) in byBounds {
            guard let count = visibleCounts[bounds] else { continue }
            if count == indices.count {
                matches[bounds] = indices.sorted {
                    if $0 == focusedIndex { return $1 != focusedIndex }
                    if $1 == focusedIndex { return false }
                    let left = candidates[$0].accessibilityOrder
                    let right = candidates[$1].accessibilityOrder
                    return left == right ? $0 < $1 : left < right
                }[...]
            } else if let focusedIndex, indices.contains(focusedIndex) {
                matches[bounds] = [focusedIndex][...]
            }
        }
        var ordered = visibleStack.compactMap { matches[$0]?.popFirst() }
        if let index = ordered.firstIndex(where: { $0 == focusedIndex }) {
            ordered.insert(ordered.remove(at: index), at: 0)
        }
        return ordered
    }
}

import Foundation

public struct SwitcherWindowBounds: Hashable {
    public let pid: Int32
    public let frame: CGRect

    public init(pid: Int32, frame: CGRect) {
        self.pid = pid
        self.frame = CGRect(x: frame.minX.rounded(), y: frame.minY.rounded(),
                            width: frame.width.rounded(), height: frame.height.rounded())
    }

    public static func initialIndex(in windows: [Self?], frontToBack: [Self],
                                    focusedIndex: Int?, preferredScreen: CGRect?) -> Int? {
        var stack = frontToBack
        if let focusedIndex, windows.indices.contains(focusedIndex),
           let focused = windows[focusedIndex], let front = stack.firstIndex(of: focused) {
            stack.remove(at: front)
        }
        let others = windows.indices.filter { $0 != focusedIndex }
        let candidates = Dictionary(grouping: others, by: { windows[$0] })
        let visibleCounts = stack.reduce(into: [Self: Int]()) { $0[$1, default: 0] += 1 }
        var firstOther: Int?
        var ambiguousVisible: Int?
        for window in stack {
            guard let matches = candidates[window], visibleCounts[window] == matches.count,
                  let index = matches.first else { continue }
            if matches.count > 1 {
                if ambiguousVisible == nil { ambiguousVisible = index }
                continue
            }
            if preferredScreen?.intersects(window.frame) != false { return index }
            if firstOther == nil { firstOther = index }
        }
        return firstOther ?? ambiguousVisible ?? focusedIndex
    }
}

import Foundation

public enum ThumbnailMatching {
    public struct Sources {
        private var windows: [UInt32: SwitcherWindowBounds] = [:]

        public init() {}

        public mutating func insert(id: UInt32, pid: Int32, frame: CGRect) {
            windows[id] = SwitcherWindowBounds(pid: pid, frame: frame)
        }

        public func contains(id: UInt32, pid: Int32, frame: CGRect) -> Bool {
            windows[id] == SwitcherWindowBounds(pid: pid, frame: frame)
        }
    }

    public struct Window {
        public let pid: Int32
        public let frame: CGRect
        public let title: String?
        private let bundleID: String?

        public init(pid: Int32, frame: CGRect, title: String?, bundleID: String? = nil) {
            self.pid = pid
            self.frame = frame
            self.title = title.flatMap { $0.isEmpty ? nil : $0 }
            self.bundleID = bundleID
        }

        fileprivate func matchesUniqueCaptureTitle(_ captureTitle: String?) -> Bool {
            guard let title, let captureTitle else { return true }
            if title == captureTitle { return true }
            guard bundleID == "com.google.Chrome",
                  let page = title.range(of: captureTitle, options: [.anchored, .literal]) else { return false }
            let decoration = title[page.upperBound...]
            return decoration.wholeMatch(of: #/ - (?:.+ - )?Google Chrome - .+/#.dotMatchesNewlines()) != nil
        }
    }

    public static func matchedIndices(for appKitWindows: [Window], in topLeftWindows: [Window],
                                      primaryHeight: CGFloat) -> [Int: Int] {
        let appKitGroups = Dictionary(grouping: appKitWindows.indices) { index in
            let window = appKitWindows[index]
            let frame = CoordinateConverter.appKitToAX(window.frame, primaryHeight: primaryHeight)
            return SwitcherWindowBounds(pid: window.pid, frame: frame)
        }
        let captureGroups = Dictionary(grouping: topLeftWindows.indices) { index in
            let window = topLeftWindows[index]
            return SwitcherWindowBounds(pid: window.pid, frame: window.frame)
        }

        var matches: [Int: Int] = [:]
        for (bounds, candidates) in appKitGroups {
            guard let captures = captureGroups[bounds] else { continue }
            if candidates.count == 1, captures.count == 1 {
                let candidate = candidates[0], capture = captures[0]
                if appKitWindows[candidate].matchesUniqueCaptureTitle(topLeftWindows[capture].title) {
                    matches[candidate] = capture
                }
                continue
            }

            let candidatesByTitle = Dictionary(grouping: candidates, by: { appKitWindows[$0].title })
            let capturesByTitle = Dictionary(grouping: captures, by: { topLeftWindows[$0].title })
            for (title, indices) in candidatesByTitle {
                guard let title, indices.count == 1,
                      let matching = capturesByTitle[title], matching.count == 1 else { continue }
                matches[indices[0]] = matching[0]
            }
        }
        return matches
    }
}

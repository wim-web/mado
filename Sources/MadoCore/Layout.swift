import Foundation
import CoreGraphics

public enum LayoutKind: String, Codable, CaseIterable, Sendable {
    case leftHalf, rightHalf, topHalf, bottomHalf, maximize, center, left60, right40, left40, right60
    case topLeft, topRight, bottomLeft, bottomRight
    case firstThird, centerThird, lastThird, firstTwoThirds, lastTwoThirds
    case larger, smaller

    public var title: String {
        switch self {
        case .leftHalf: return "左半分"
        case .rightHalf: return "右半分"
        case .topHalf: return "上半分"
        case .bottomHalf: return "下半分"
        case .maximize: return "最大化"
        case .center: return "中央"
        case .left60: return "左60%"
        case .right40: return "右40%"
        case .left40: return "左40%"
        case .right60: return "右60%"
        case .topLeft: return "左上"
        case .topRight: return "右上"
        case .bottomLeft: return "左下"
        case .bottomRight: return "右下"
        case .firstThird: return "左／上 1/3"
        case .centerThird: return "中央 1/3"
        case .lastThird: return "右／下 1/3"
        case .firstTwoThirds: return "左／上 2/3"
        case .lastTwoThirds: return "右／下 2/3"
        case .larger: return "拡大"
        case .smaller: return "縮小"
        }
    }
}

public enum LayoutCalculator {
    /// 可視領域（Dock とメニューバーを除いた領域）内に配置する矩形を返す。
    /// すべて AppKit 座標。可視領域が縦置き・負座標でもそのまま成立する。
    public static func frame(for kind: LayoutKind, visibleFrame: CGRect, currentFrame: CGRect,
                             minimumSize: CGSize = CGSize(width: 120, height: 80)) -> CGRect {
        frame(for: kind, visibleFrame: visibleFrame, currentFrame: currentFrame, minimumSize: minimumSize, repeated: false)
    }

    static func frame(for kind: LayoutKind, visibleFrame v: CGRect, currentFrame: CGRect,
                      minimumSize: CGSize = CGSize(width: 120, height: 80), repeated: Bool) -> CGRect {
        func integral(_ r: CGRect) -> CGRect {
            let x = r.minX.rounded(.down)
            let y = r.minY.rounded(.down)
            let maxX = r.maxX.rounded(.down)
            let maxY = r.maxY.rounded(.down)
            return CGRect(x: x, y: y, width: max(minimumSize.width, maxX - x), height: max(minimumSize.height, maxY - y))
        }

        func anchored(width: CGFloat, height: CGFloat, right: Bool = false, top: Bool = false) -> CGRect {
            CGRect(x: right ? v.maxX - width : v.minX, y: top ? v.maxY - height : v.minY,
                   width: width, height: height)
        }

        func cycle(_ first: CGRect, _ others: CGRect...) -> CGRect {
            guard repeated else { return integral(first) }
            let frames = ([first] + others).map(integral)
            func distance(_ frame: CGRect) -> CGFloat {
                abs(frame.minX - currentFrame.minX) + abs(frame.minY - currentFrame.minY)
                    + abs(frame.maxX - currentFrame.maxX) + abs(frame.maxY - currentFrame.maxY)
            }
            let current = frames.indices.min { distance(frames[$0]) < distance(frames[$1]) } ?? 0
            return frames[(current + 1) % frames.count]
        }

        switch kind {
        case .maximize:
            return integral(v)
        case .leftHalf, .rightHalf, .topLeft, .topRight, .bottomLeft, .bottomRight:
            let isHalf = kind == .leftHalf || kind == .rightHalf
            let right = kind == .rightHalf || kind == .topRight || kind == .bottomRight
            let top = kind == .topLeft || kind == .topRight
            let halfWidth = (v.width / 2).rounded(.down)
            let firstWidth = kind == .rightHalf ? v.width - halfWidth : halfWidth
            let height = isHalf ? v.height : (v.height / 2).rounded(.down)
            return cycle(anchored(width: firstWidth, height: height, right: right, top: top),
                         anchored(width: (v.width * 2 / 3).rounded(.down), height: height, right: right, top: top),
                         anchored(width: (v.width / 3).rounded(.down), height: height, right: right, top: top))
        case .topHalf, .bottomHalf:
            let top = kind == .topHalf
            let halfHeight = (v.height / 2).rounded(.down)
            return cycle(anchored(width: v.width, height: top ? v.height - halfHeight : halfHeight, top: top),
                         anchored(width: v.width, height: (v.height * 2 / 3).rounded(.down), top: top),
                         anchored(width: v.width, height: (v.height / 3).rounded(.down), top: top))
        case .firstThird, .centerThird, .lastThird, .firstTwoThirds, .lastTwoThirds:
            let landscape = v.width > v.height
            let span = landscape ? v.width : v.height
            let third = (span / 3).rounded(.down)
            func outerThirds(_ length: CGFloat) -> (first: CGRect, last: CGRect) {
                if landscape {
                    return (anchored(width: length, height: v.height), anchored(width: length, height: v.height, right: true))
                }
                return (anchored(width: v.width, height: length, top: true), anchored(width: v.width, height: length))
            }
            let ends = outerThirds(third)
            let middle = landscape ? ends.first.offsetBy(dx: third, dy: 0) : ends.last.offsetBy(dx: 0, dy: third)
            switch kind {
            case .firstThird: return cycle(ends.first, middle, ends.last)
            case .lastThird: return cycle(ends.last, middle, ends.first)
            case .firstTwoThirds, .lastTwoThirds:
                let ends = outerThirds((span * 2 / 3).rounded(.down))
                return kind == .firstTwoThirds ? cycle(ends.first, ends.last) : cycle(ends.last, ends.first)
            default: return integral(middle)
            }
        case .larger, .smaller:
            return resizedFrame(currentFrame, in: v, step: kind == .larger ? 30 : -30)
        case .left60:
            let w = (v.width * 0.6).rounded(.down)
            return integral(CGRect(x: v.minX, y: v.minY, width: w, height: v.height))
        case .right40:
            let split = (v.width * 0.6).rounded(.down)
            return integral(CGRect(x: v.minX + split, y: v.minY, width: v.width - split, height: v.height))
        case .left40:
            let w = v.width - (v.width * 0.6).rounded(.down)
            return integral(CGRect(x: v.minX, y: v.minY, width: w, height: v.height))
        case .right60:
            let w = (v.width * 0.6).rounded(.down)
            return integral(CGRect(x: v.maxX - w, y: v.minY, width: w, height: v.height))
        case .center:
            let w = min(max(currentFrame.width, minimumSize.width), v.width)
            let h = min(max(currentFrame.height, minimumSize.height), v.height)
            let x = v.minX + ((v.width - w) / 2).rounded(.down)
            let y = v.minY + ((v.height - h) / 2).rounded(.down)
            return integral(CGRect(x: x, y: y, width: w, height: h))
        }
    }

    private static func resizedFrame(_ frame: CGRect, in bounds: CGRect, step: CGFloat) -> CGRect {
        let edgeTolerance: CGFloat = 5
        let left = abs(frame.minX - bounds.minX) <= edgeTolerance
        let right = abs(frame.maxX - bounds.maxX) <= edgeTolerance
        let bottom = abs(frame.minY - bounds.minY) <= edgeTolerance
        let top = abs(frame.maxY - bounds.maxY) <= edgeTolerance
        let shrinkingMaximized = step < 0 && left && right && bottom && top

        let width = min(bounds.width, left && right && !shrinkingMaximized ? bounds.width : frame.width + step)
        let height = min(bounds.height, bottom && top && !shrinkingMaximized ? bounds.height : frame.height + step)
        if step < 0 && (width < max(1, floor(bounds.width / 4)) || height < max(1, floor(bounds.height / 4))) {
            return frame
        }

        var x = frame.midX - width / 2
        var y = frame.midY - height / 2
        if !shrinkingMaximized {
            if left { x = bounds.minX } else if right { x = bounds.maxX - width }
            if bottom { y = bounds.minY } else if top { y = bounds.maxY - height }
        }
        return CoordinateConverter.clamp(CGRect(x: x, y: y, width: width, height: height), into: bounds, minimumSize: .zero)
    }

    /// 隣の画面へ同じ相対位置で移動する。見つからなければ nil。
    public static func adjacentDisplayFrame(currentFrame: CGRect, currentDisplayID: UInt32?, displays: [DisplayInfo], direction: Int) -> (frame: CGRect, displayID: UInt32)? {
        guard displays.count > 1 else { return nil }
        let ordered = displays.sorted {
            if $0.frame.midX != $1.frame.midX { return $0.frame.midX < $1.frame.midX }
            return $0.frame.midY < $1.frame.midY
        }
        guard let currentID = currentDisplayID,
              let index = ordered.firstIndex(where: { $0.id == currentID }) else { return nil }
        let nextIndex = (index + direction + ordered.count) % ordered.count
        let from = ordered[index]
        let to = ordered[nextIndex]
        let nx = (currentFrame.minX - from.frame.minX) / max(1, from.frame.width)
        let ny = (currentFrame.minY - from.frame.minY) / max(1, from.frame.height)
        let nw = currentFrame.width / max(1, from.frame.width)
        let nh = currentFrame.height / max(1, from.frame.height)
        let raw = CGRect(x: to.frame.minX + nx * to.frame.width,
                         y: to.frame.minY + ny * to.frame.height,
                         width: nw * to.frame.width,
                         height: nh * to.frame.height)
        return (CoordinateConverter.clamp(raw, into: to.visibleFrame), to.id)
    }
}

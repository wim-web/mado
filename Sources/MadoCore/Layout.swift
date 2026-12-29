import Foundation
import CoreGraphics

public enum LayoutKind: String, Codable, CaseIterable, Sendable {
    case leftHalf, rightHalf, topHalf, bottomHalf, maximize, center, left60, right40, left40, right60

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
        }
    }

    public var keyHint: String {
        switch self {
        case .leftHalf: return "⌥←"
        case .rightHalf: return "⌥→"
        case .topHalf: return "⌥↑"
        case .bottomHalf: return "⌥↓"
        case .maximize: return "⌃⌥M"
        case .center: return "⌃⌥C"
        case .left60: return "⌃⌥1"
        case .right40: return "⌃⌥2"
        case .left40: return "⌃⌥3"
        case .right60: return "⌃⌥4"
        }
    }
}

public enum LayoutCalculator {
    /// 可視領域（Dock とメニューバーを除いた領域）内に配置する矩形を返す。
    /// すべて AppKit 座標。可視領域が縦置き・負座標でもそのまま成立する。
    public static func frame(for kind: LayoutKind, visibleFrame v: CGRect, currentFrame: CGRect,
                             minimumSize: CGSize = CGSize(width: 120, height: 80)) -> CGRect {
        func integral(_ r: CGRect) -> CGRect {
            let x = r.minX.rounded(.down)
            let y = r.minY.rounded(.down)
            let maxX = r.maxX.rounded(.down)
            let maxY = r.maxY.rounded(.down)
            return CGRect(x: x, y: y, width: max(minimumSize.width, maxX - x), height: max(minimumSize.height, maxY - y))
        }

        switch kind {
        case .maximize:
            return integral(v)
        case .leftHalf:
            let w = (v.width / 2).rounded(.down)
            return integral(CGRect(x: v.minX, y: v.minY, width: w, height: v.height))
        case .rightHalf:
            let w = (v.width / 2).rounded(.down)
            return integral(CGRect(x: v.minX + w, y: v.minY, width: v.width - w, height: v.height))
        case .bottomHalf:
            let h = (v.height / 2).rounded(.down)
            return integral(CGRect(x: v.minX, y: v.minY, width: v.width, height: h))
        case .topHalf:
            let h = (v.height / 2).rounded(.down)
            return integral(CGRect(x: v.minX, y: v.minY + h, width: v.width, height: v.height - h))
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

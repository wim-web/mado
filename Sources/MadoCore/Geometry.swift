import Foundation
import CoreGraphics

/// 画面 1 枚分の情報。frame / visibleFrame は AppKit のグローバル座標（左下原点）。
public struct DisplayInfo: Codable, Equatable, Sendable {
    public var id: UInt32
    public var name: String
    public var frame: CGRect
    public var visibleFrame: CGRect

    public init(id: UInt32, name: String, frame: CGRect, visibleFrame: CGRect) {
        self.id = id
        self.name = name
        self.frame = frame
        self.visibleFrame = visibleFrame
    }

    /// 画面構成の識別子。ディスプレイ ID は再接続で変わることがあるため、
    /// 名前と解像度で構成を表す（復元時は ID → 名前の順に照合する）。
    public var signature: String {
        "\(name):\(Int(frame.width.rounded()))x\(Int(frame.height.rounded()))"
    }
}

public func displaySignature(_ displays: [DisplayInfo]) -> String {
    displays.map(\.signature).sorted().joined(separator: "|")
}

/// AppKit（左下原点）と Accessibility / CGWindow（左上原点）の座標変換。
/// どちらもプライマリ画面の左下 / 左上を基準にしたグローバル座標。
public enum CoordinateConverter {
    public static func appKitToAX(_ rect: CGRect, primaryHeight: CGFloat) -> CGRect {
        CGRect(x: rect.minX, y: primaryHeight - rect.maxY, width: rect.width, height: rect.height)
    }

    public static func axToAppKit(_ rect: CGRect, primaryHeight: CGFloat) -> CGRect {
        CGRect(x: rect.minX, y: primaryHeight - rect.maxY, width: rect.width, height: rect.height)
    }

    /// 画面外にはみ出さないよう可視領域内へ収める。サイズは可視領域を超えない。
    public static func clamp(_ rect: CGRect, into bounds: CGRect, minimumSize: CGSize = CGSize(width: 120, height: 80)) -> CGRect {
        let width = max(minimumSize.width, min(rect.width, bounds.width))
        let height = max(minimumSize.height, min(rect.height, bounds.height))
        let w = min(width, bounds.width)
        let h = min(height, bounds.height)
        let x = min(max(rect.minX, bounds.minX), bounds.maxX - w)
        let y = min(max(rect.minY, bounds.minY), bounds.maxY - h)
        return CGRect(x: x.rounded(.down), y: y.rounded(.down), width: w.rounded(.down), height: h.rounded(.down))
    }
}

/// フォーカス減光用: 画面のうち対象窓の矩形を除いた領域を最大 4 つの矩形に分割する。
public enum FocusRegionCalculator {
    public static func dimRegions(around target: CGRect, in screen: CGRect) -> [CGRect] {
        let t = target.intersection(screen)
        if t.isNull || t.width < 1 || t.height < 1 { return [screen] }
        var rects: [CGRect] = []
        if t.minY > screen.minY {
            rects.append(CGRect(x: screen.minX, y: screen.minY, width: screen.width, height: t.minY - screen.minY))
        }
        if t.maxY < screen.maxY {
            rects.append(CGRect(x: screen.minX, y: t.maxY, width: screen.width, height: screen.maxY - t.maxY))
        }
        if t.minX > screen.minX {
            rects.append(CGRect(x: screen.minX, y: t.minY, width: t.minX - screen.minX, height: t.height))
        }
        if t.maxX < screen.maxX {
            rects.append(CGRect(x: t.maxX, y: t.minY, width: screen.maxX - t.maxX, height: t.height))
        }
        return rects.filter { $0.width > 0.5 && $0.height > 0.5 }
    }
}

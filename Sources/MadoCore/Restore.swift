import Foundation
import CoreGraphics

public struct SavedWindow: Codable, Equatable, Sendable {
    public var bundleID: String
    public var appName: String
    public var title: String
    public var ordinal: Int
    public var displayID: UInt32
    public var displayName: String
    /// 画面 frame に対する 0...1 の正規化矩形（AppKit 座標）。
    public var normalizedFrame: CGRect
    /// 保存時の絶対矩形（AppKit 座標）。
    public var frame: CGRect

    public init(bundleID: String, appName: String, title: String, ordinal: Int, displayID: UInt32, displayName: String, normalizedFrame: CGRect, frame: CGRect) {
        self.bundleID = bundleID
        self.appName = appName
        self.title = title
        self.ordinal = ordinal
        self.displayID = displayID
        self.displayName = displayName
        self.normalizedFrame = normalizedFrame
        self.frame = frame
    }

    public static func normalized(frame: CGRect, in display: DisplayInfo) -> CGRect {
        let f = display.frame
        guard f.width > 0, f.height > 0 else { return .zero }
        return CGRect(x: (frame.minX - f.minX) / f.width,
                      y: (frame.minY - f.minY) / f.height,
                      width: frame.width / f.width,
                      height: frame.height / f.height)
    }
}

public struct SavedLayout: Codable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var displaySignature: String
    public var savedAt: Date
    public var windows: [SavedWindow]

    public init(id: UUID = UUID(), name: String, displaySignature: String, savedAt: Date = Date(), windows: [SavedWindow]) {
        self.id = id
        self.name = name
        self.displaySignature = displaySignature
        self.savedAt = savedAt
        self.windows = windows
    }
}

public struct RestoreTarget: Equatable, Sendable {
    public var savedIndex: Int
    public var frame: CGRect
    public var displayID: UInt32
}

public enum RestorePlanner {
    /// 保存時の画面を現在の画面から探す。ID → 名前 → プライマリの順にフォールバック。
    public static func display(for saved: SavedWindow, in displays: [DisplayInfo]) -> DisplayInfo? {
        if let d = displays.first(where: { $0.id == saved.displayID }) { return d }
        if let d = displays.first(where: { $0.name == saved.displayName }) { return d }
        return displays.first
    }

    /// 保存された窓の目標矩形を現在の画面構成に合わせて解決する。
    /// 存在しない画面には移動せず、必ずいずれかの画面の可視領域内に収める。
    public static func plan(windows: [SavedWindow], displays: [DisplayInfo]) -> [RestoreTarget] {
        guard !displays.isEmpty else { return [] }
        return windows.enumerated().map { index, saved in
            guard let display = display(for: saved, in: displays) else {
                return RestoreTarget(savedIndex: index, frame: saved.frame, displayID: displays[0].id)
            }
            let base = display.frame
            let raw = CGRect(x: base.minX + saved.normalizedFrame.minX * base.width,
                             y: base.minY + saved.normalizedFrame.minY * base.height,
                             width: saved.normalizedFrame.width * base.width,
                             height: saved.normalizedFrame.height * base.height)
            // 可視領域（Dock / メニューバー）を避けつつ、その画面の外に出さない。
            let clamped = CoordinateConverter.clamp(raw, into: display.visibleFrame)
            return RestoreTarget(savedIndex: index, frame: clamped, displayID: display.id)
        }
    }
}

public struct WindowCandidate: Equatable, Sendable {
    public var bundleID: String
    public var appName: String
    public var title: String
    public var ordinal: Int

    public init(bundleID: String, appName: String, title: String, ordinal: Int) {
        self.bundleID = bundleID
        self.appName = appName
        self.title = title
        self.ordinal = ordinal
    }
}

public struct WindowMatch: Equatable, Sendable {
    public var savedIndex: Int
    public var candidateIndex: Int
}

public enum WindowMatcher {
    private struct Key: Hashable {
        let bundle: String
        let title: String
    }

    /// ウィンドウの並び順は前面にしただけでも変わる。保存時と復元時の双方で
    /// アプリとタイトルから1つに特定できる窓だけを動かす。
    public static func match(saved: [SavedWindow], candidates: [WindowCandidate]) -> [WindowMatch] {
        let savedKeys = saved.map { Key(bundle: $0.bundleID, title: $0.title) }
        let old = Dictionary(grouping: saved.indices, by: { savedKeys[$0] })
        let current = Dictionary(grouping: candidates.indices, by: { index in
            Key(bundle: candidates[index].bundleID, title: candidates[index].title)
        })
        return savedKeys.enumerated().compactMap { index, key in
            guard !key.bundle.isEmpty, !key.title.isEmpty, old[key]?.count == 1,
                  let matches = current[key], matches.count == 1 else { return nil }
            return WindowMatch(savedIndex: index, candidateIndex: matches[0])
        }
    }
}

import Foundation

/// Carbon の RegisterEventHotKey に渡す値。AppKit 非依存でテストできるように数値で保持する。
public struct Shortcut: Codable, Equatable, Sendable {
    public var keyCode: UInt32
    public var modifiers: UInt32
    public var display: String

    public static let cmd: UInt32 = 256
    public static let shift: UInt32 = 512
    public static let option: UInt32 = 2048
    public static let control: UInt32 = 4096

    /// ⌥⌘K（⌃Tab と ⌃⌘矢印は奪わない）
    public static let defaultShortcut = Shortcut(keyCode: 40, modifiers: option | cmd, display: "⌥⌘K")

    public init(keyCode: UInt32, modifiers: UInt32, display: String) {
        self.keyCode = keyCode
        self.modifiers = modifiers
        self.display = display
    }

    /// 既存の ⌃Tab / ⌃⌘矢印 と衝突するか。
    public var conflictsWithReserved: Bool {
        let ctrlOnly = modifiers == Shortcut.control
        let ctrlCmd = modifiers == (Shortcut.control | Shortcut.cmd)
        let ctrlShift = modifiers == (Shortcut.control | Shortcut.shift)
        if keyCode == 48 && (ctrlOnly || ctrlShift) { return true } // Tab
        if (123...126).contains(keyCode) && (ctrlCmd || ctrlOnly) { return true } // 矢印
        return false
    }

    public var hasModifier: Bool {
        modifiers & (Shortcut.cmd | Shortcut.control | Shortcut.option) != 0
    }

    public static func displayString(modifiers: UInt32, key: String) -> String {
        var s = ""
        if modifiers & control != 0 { s += "⌃" }
        if modifiers & option != 0 { s += "⌥" }
        if modifiers & shift != 0 { s += "⇧" }
        if modifiers & cmd != 0 { s += "⌘" }
        return s + key
    }
}

import CoreGraphics
import Foundation

public struct ReferenceShortcuts: Sendable {
    public let cycle: Shortcut
    public let rectangle: [String: Shortcut]
    public let disabled: Set<String>
    public let repeatResize: Bool

    private static let altTabKeys = ["holdShortcut", "nextWindowShortcut"]
    private static let rectangleActions = [
        "leftHalf", "rightHalf", "topHalf", "bottomHalf", "center", "maximize",
        "topLeft", "topRight", "bottomLeft", "bottomRight",
        "firstThird", "centerThird", "lastThird", "firstTwoThirds", "lastTwoThirds",
        "larger", "smaller", "previousDisplay", "nextDisplay", "restore", "maximizeHeight",
    ]
    private static let repeatModeKey = "subsequentExecutionMode"

    public init(altTab: [String: Any], rectangle: [String: Any]) {
        let hold = Self.shortcutString(altTab["holdShortcut"]) ?? ""
        let holdModifiers = Self.modifiers(in: hold[...])
        let next = Self.shortcutString(altTab["nextWindowShortcut"]).flatMap(Self.cycleKey)
        cycle = Self.makeShortcut(
            keyCode: next?.code ?? 48,
            modifiers: (holdModifiers == 0 ? Shortcut.option : holdModifiers) | (next?.modifiers ?? 0)
        )

        var bindings: [String: Shortcut] = [:]
        var disabled: Set<String> = []
        for action in Self.rectangleActions {
            guard let binding = rectangle[action] as? [String: Any] else { continue }
            if binding.isEmpty {
                disabled.insert(action)
            } else if let keyCode = Self.unsignedInteger(binding["keyCode"]), keyCode < 128,
                      let flags = Self.unsignedInteger(binding["modifierFlags"]) {
                bindings[action] = Self.makeShortcut(keyCode: keyCode, modifiers: Self.carbonModifiers(flags))
            }
        }
        self.rectangle = bindings
        self.disabled = disabled
        let mode = rectangle[Self.repeatModeKey] as? Int ?? 0
        repeatResize = ![1, 2, 4, 6].contains(mode)
    }

    public static func local() -> ReferenceShortcuts {
        ReferenceShortcuts(
            altTab: localValues(keys: altTabKeys, domain: "com.lwouis.alt-tab-macos"),
            rectangle: localValues(keys: rectangleActions + [repeatModeKey], domain: "com.knollsoft.Rectangle")
        )
    }

    private static func localValues(keys: [String], domain: String) -> [String: Any] {
        CFPreferencesCopyMultiple(keys as CFArray, domain as CFString,
                                  kCFPreferencesCurrentUser, kCFPreferencesAnyHost) as? [String: Any] ?? [:]
    }

    private static func unsignedInteger(_ value: Any?) -> UInt32? {
        guard let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() else { return nil }
        return number as? UInt32
    }

    private static func carbonModifiers(_ value: UInt32) -> UInt32 {
        let flags = CGEventFlags(rawValue: UInt64(value))
        var modifiers: UInt32 = 0
        if flags.contains(.maskControl) { modifiers |= Shortcut.control }
        if flags.contains(.maskAlternate) { modifiers |= Shortcut.option }
        if flags.contains(.maskShift) { modifiers |= Shortcut.shift }
        if flags.contains(.maskCommand) { modifiers |= Shortcut.cmd }
        return modifiers
    }

    private static let modifierGlyphs: [Character: UInt32] = [
        "⌃": Shortcut.control, "⌥": Shortcut.option, "⇧": Shortcut.shift, "⌘": Shortcut.cmd,
    ]

    private static func modifiers(in glyphs: Substring) -> UInt32 {
        glyphs.reduce(0) { $0 | (modifierGlyphs[$1] ?? 0) }
    }

    private static func shortcutString(_ value: Any?) -> String? {
        (value as? [String: Any])?["string"] as? String ?? value as? String
    }

    private static func cycleKey(_ shortcut: String) -> (code: UInt32, modifiers: UInt32)? {
        let prefix = shortcut.prefix { modifierGlyphs[$0] != nil }
        let label = shortcut.dropFirst(prefix.count).uppercased()
        let code = keyAliases[label] ?? keyLabels.first(where: { $0.value.uppercased() == label })?.key
        if let code { return (code, modifiers(in: prefix)) }
        if label.hasPrefix("<"), label.hasSuffix(">"),
           let code = UInt32(label.dropFirst().dropLast()), code < 128 {
            return (code, modifiers(in: prefix))
        }
        return nil
    }

    private static func makeShortcut(keyCode: UInt32, modifiers: UInt32) -> Shortcut {
        Shortcut(keyCode: keyCode, modifiers: modifiers,
                 display: Shortcut.displayString(modifiers: modifiers, key: keyLabels[keyCode] ?? "キー \(keyCode)"))
    }

    private static let keyAliases: [String: UInt32] = [
        "TAB": 48, "\t": 48, "RETURN": 36, "ENTER": 36, "ESC": 53, "ESCAPE": 53, " ": 49,
    ]

    private static let keyLabels: [UInt32: String] = [
        0: "A", 1: "S", 2: "D", 3: "F", 4: "H", 5: "G", 6: "Z", 7: "X", 8: "C", 9: "V",
        11: "B", 12: "Q", 13: "W", 14: "E", 15: "R", 16: "Y", 17: "T", 18: "1", 19: "2",
        20: "3", 21: "4", 22: "6", 23: "5", 24: "=", 25: "9", 26: "7", 27: "-", 28: "8", 29: "0",
        30: "]", 31: "O", 32: "U", 33: "[", 34: "I", 35: "P", 36: "↩", 37: "L", 38: "J", 39: "'",
        40: "K", 41: ";", 42: "\\", 43: ",", 44: "/", 45: "N", 46: "M", 47: ".", 48: "⇥", 49: "Space",
        50: "`", 51: "⌫", 53: "⎋", 64: "F17", 71: "Clear", 76: "⌤", 79: "F18", 80: "F19", 90: "F20",
        96: "F5", 97: "F6", 98: "F7", 99: "F3", 100: "F8", 101: "F9", 102: "英数", 103: "F11",
        104: "かな", 105: "F13", 106: "F16", 107: "F14", 109: "F10", 111: "F12", 113: "F15", 114: "Help",
        115: "Home", 116: "Page Up", 117: "⌦", 118: "F4", 119: "End", 120: "F2", 121: "Page Down",
        122: "F1", 123: "←", 124: "→", 125: "↓", 126: "↑",
    ]
}

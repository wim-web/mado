import Foundation

public extension Shortcut {
    func matches(_ other: Shortcut) -> Bool {
        keyCode == other.keyCode && modifiers == other.modifiers
    }

    var reversedCycle: Shortcut {
        let key = String(display.drop(while: { "⌃⌥⇧⌘".contains($0) }))
        let flags = modifiers | Shortcut.shift
        return Shortcut(keyCode: keyCode, modifiers: flags, display: Shortcut.displayString(modifiers: flags, key: key))
    }
}

public struct ControlProfile: Codable, Equatable {
    public let launcher: Shortcut
    public let cycle: Shortcut?
    public let placements: PlacementSettings

    public init(launcher: Shortcut, cycle: Shortcut?, placements: PlacementSettings) {
        self.launcher = launcher
        self.cycle = cycle
        self.placements = placements
    }

    public var error: String? {
        if let error = placements.validationError(launcher: launcher) { return error }
        guard let cycle else { return nil }
        guard cycle.modifiers & Shortcut.shift == 0 else {
            return "逆順の切り替えに Shift を使います。Shift を含まないキーを選んでください。"
        }
        for chord in [cycle, cycle.reversedCycle] {
            if launcher.matches(chord) || placements.match(keyCode: chord.keyCode, modifiers: chord.modifiers) != nil {
                return "切り替えキー \(chord.display) はほかの操作で使用中です。"
            }
            if let error = placements.validationError(launcher: chord) { return error }
        }
        return nil
    }

    public static func starting(from saved: Self?, legacy: Shortcut?, reference: ReferenceShortcuts) -> Self {
        if let saved, saved.cycle != nil, saved.error == nil { return saved }
        let launcher = saved?.launcher ?? legacy ?? .defaultShortcut
        var placements = saved?.placements ?? PlacementSettings()
        if let conflict = placements.match(keyCode: launcher.keyCode, modifiers: launcher.modifiers) {
            placements.setShortcut(nil, for: conflict)
        }
        let builtIns = LayoutKind.allCases.map(Placement.builtIn).filter { !placements.hasOverride(for: $0) }
        for action in builtIns where reference.disabled.contains(action.id) || reference.rectangle[action.id] != nil {
            placements.setShortcut(nil, for: action)
        }
        for action in builtIns {
            guard let key = reference.rectangle[action.id] else { continue }
            var next = placements
            next.setShortcut(key, for: action)
            if next.validationError(launcher: launcher) == nil { placements = next }
        }
        let base = Self(launcher: launcher, cycle: nil, placements: placements)
        let valid = base.error == nil ? base : Self(launcher: .defaultShortcut, cycle: nil, placements: .init())
        let candidate = Self(launcher: valid.launcher, cycle: reference.cycle, placements: valid.placements)
        return candidate.error == nil ? candidate : valid
    }
}

public extension ReferenceShortcuts {
    func initialShortcut(for action: Placement) -> Shortcut? {
        if disabled.contains(action.id) { return nil }
        return rectangle[action.id] ?? action.defaultShortcut
    }

    func owner(of key: Shortcut, altTabRunning: Bool, rectangleRunning: Bool) -> String? {
        if altTabRunning && (cycle.matches(key) || cycle.reversedCycle.matches(key)) { return "AltTab" }
        if rectangleRunning && rectangle.values.contains(where: { $0.matches(key) }) { return "Rectangle" }
        return nil
    }
}

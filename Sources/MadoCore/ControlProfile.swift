import Foundation

public extension Shortcut {
    func matches(_ other: Shortcut) -> Bool {
        keyCode == other.keyCode && modifiers == other.modifiers
    }

    var reversedCycle: Shortcut {
        let flags = modifiers | Shortcut.shift
        return Shortcut(keyCode: keyCode, modifiers: flags, display: Shortcut.displayString(modifiers: flags, key: keyLabel))
    }
}

public struct ControlProfile: Codable, Equatable {
    public let cycle: Shortcut?
    public let placements: PlacementSettings

    public init(cycle: Shortcut?, placements: PlacementSettings) {
        self.cycle = cycle
        self.placements = placements
    }

    public var error: String? { placements.validationError(cycle: cycle) }

    public static func starting(from saved: Self?, reference: ReferenceShortcuts) -> Self {
        if let saved, saved.cycle != nil, saved.error == nil { return saved }
        var placements = saved?.placements ?? PlacementSettings()
        let builtIns = LayoutKind.allCases.map(Placement.builtIn).filter { !placements.hasOverride(for: $0) }
        for action in builtIns where reference.disabled.contains(action.id) || reference.rectangle[action.id] != nil {
            placements.setShortcut(nil, for: action)
        }
        for action in builtIns {
            guard let key = reference.rectangle[action.id] else { continue }
            var next = placements
            next.setShortcut(key, for: action)
            if next.validationError() == nil { placements = next }
        }
        let base = Self(cycle: nil, placements: placements)
        let valid = base.error == nil ? base : Self(cycle: nil, placements: .init())
        let candidate = Self(cycle: reference.cycle, placements: valid.placements)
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

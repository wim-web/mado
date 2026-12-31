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

    public static let defaultCycle = Shortcut(keyCode: 48, modifiers: Shortcut.option, display: "⌥⇥")

    public static func starting(from saved: Self?) -> Self {
        if let saved, saved.error == nil { return saved }
        let stored = saved?.placements ?? PlacementSettings()
        let placements = stored.validationError() == nil ? stored : PlacementSettings()
        let cycle = placements.validationError(cycle: defaultCycle) == nil ? defaultCycle : nil
        return Self(cycle: cycle, placements: placements)
    }
}

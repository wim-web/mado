import CoreGraphics
import Foundation

public struct CustomPlacement: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    public var x: Int
    public var y: Int
    public var width: Int
    public var height: Int

    public init(id: UUID = UUID(), name: String, x: Int, y: Int, width: Int, height: Int) {
        self.id = id
        self.name = name
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    public var isValid: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && normalizedRect != nil
    }

    fileprivate var normalizedRect: CGRect? {
        guard (0..<100).contains(x), (0..<100).contains(y),
              (1...(100 - x)).contains(width), (1...(100 - y)).contains(height) else {
            return nil
        }
        return CGRect(x: CGFloat(x) / 100, y: CGFloat(100 - y - height) / 100,
                      width: CGFloat(width) / 100, height: CGFloat(height) / 100)
    }
}

public enum Placement: Equatable, Identifiable, Sendable {
    case builtIn(LayoutKind)
    case custom(CustomPlacement)

    public var id: String {
        switch self {
        case .builtIn(let kind): return kind.rawValue
        case .custom(let placement): return placement.id.uuidString
        }
    }

    public var title: String {
        switch self {
        case .builtIn(let kind): return kind.title
        case .custom(let placement): return placement.name
        }
    }

    public var defaultShortcut: Shortcut? {
        guard case .builtIn(let kind) = self else { return nil }
        let key: (code: UInt32, label: String)
        switch kind {
        case .leftHalf: key = (123, "←")
        case .rightHalf: key = (124, "→")
        case .topHalf: key = (126, "↑")
        case .bottomHalf: key = (125, "↓")
        case .maximize: key = (46, "M")
        case .center: key = (8, "C")
        case .left60: key = (18, "1")
        case .right40: key = (19, "2")
        case .left40: key = (20, "3")
        case .right60: key = (21, "4")
        case .topLeft, .topRight, .bottomLeft, .bottomRight,
             .firstThird, .centerThird, .lastThird, .firstTwoThirds, .lastTwoThirds, .larger, .smaller:
            return nil
        }
        let modifiers = Shortcut.control | Shortcut.option
        return Shortcut(keyCode: key.code, modifiers: modifiers,
                        display: Shortcut.displayString(modifiers: modifiers, key: key.label))
    }

    public var glyphRect: CGRect {
        switch self {
        case .builtIn(let kind):
            let area = CGRect(x: 0, y: 0, width: 300, height: 150)
            let sample = LayoutCalculator.frame(
                for: kind, visibleFrame: area,
                currentFrame: CGRect(x: 66, y: 33, width: 168, height: 84), minimumSize: .zero
            )
            return CGRect(x: sample.minX / area.width, y: sample.minY / area.height,
                          width: sample.width / area.width, height: sample.height / area.height)
        case .custom(let placement):
            return placement.normalizedRect ?? .zero
        }
    }

    public func frame(visibleFrame: CGRect, currentFrame: CGRect, repeated: Bool = false) -> CGRect {
        guard repeated else { return baseFrame(visibleFrame: visibleFrame, currentFrame: currentFrame) }
        let frames = PlacementSettings().frames(for: self, visibleFrame: visibleFrame, currentFrame: currentFrame)
        func distance(_ frame: CGRect) -> CGFloat {
            abs(frame.minX - currentFrame.minX) + abs(frame.minY - currentFrame.minY)
                + abs(frame.maxX - currentFrame.maxX) + abs(frame.maxY - currentFrame.maxY)
        }
        let current = frames.indices.min { distance(frames[$0]) < distance(frames[$1]) } ?? 0
        return frames[(current + 1) % frames.count]
    }

    func baseFrame(visibleFrame: CGRect, currentFrame: CGRect) -> CGRect {
        switch self {
        case .builtIn(let kind):
            return LayoutCalculator.frame(for: kind, visibleFrame: visibleFrame, currentFrame: currentFrame)
        case .custom(let placement):
            guard let rect = placement.normalizedRect else { return currentFrame }
            return CGRect(x: visibleFrame.minX + rect.minX * visibleFrame.width,
                          y: visibleFrame.minY + rect.minY * visibleFrame.height,
                          width: rect.width * visibleFrame.width,
                          height: rect.height * visibleFrame.height)
        }
    }
}

public struct PlacementSettings: Codable, Equatable, Sendable {
    public static let repeatResizeKey = "repeatResize"
    public static let defaultRepeatResize = true

    public static func repeatResizeEnabled(defaults: UserDefaults = .standard) -> Bool {
        defaults.object(forKey: repeatResizeKey) as? Bool ?? defaultRepeatResize
    }

    private enum ShortcutOverride: Codable, Equatable, Sendable {
        case assigned(Shortcut)
        case disabled
    }

    private struct Binding: Hashable {
        let keyCode: UInt32
        let modifiers: UInt32

        init(_ shortcut: Shortcut) {
            keyCode = shortcut.keyCode
            modifiers = shortcut.modifiers
        }

        var isReserved: Bool {
            switch (modifiers, keyCode) {
            case (_, 36), (_, 53), (_, 76): return true
            case (Shortcut.cmd, 6), (Shortcut.cmd, 12), (Shortcut.cmd, 1), (Shortcut.cmd, 43): return true
            default: return false
            }
        }
    }

    public var custom: [CustomPlacement] = []
    private var overrides: [String: ShortcutOverride] = [:]
    private var stepOverrides: [String: [PlacementStep]]?

    public func steps(for placement: Placement) -> [PlacementStep] {
        stepOverrides?[placement.id] ?? placement.defaultSteps
    }

    public mutating func setSteps(_ steps: [PlacementStep], for placement: Placement) {
        var overrides = stepOverrides ?? [:]
        overrides[placement.id] = steps == placement.defaultSteps ? nil : steps
        stepOverrides = overrides.isEmpty ? nil : overrides
    }

    public func frames(for placement: Placement, visibleFrame: CGRect, currentFrame: CGRect) -> [CGRect] {
        var current = placement.baseFrame(visibleFrame: visibleFrame, currentFrame: currentFrame)
        var frames = [current]
        for step in steps(for: placement) {
            guard let next = step.frame(for: placement, in: self, visibleFrame: visibleFrame, currentFrame: current) else { continue }
            frames.append(next)
            current = next
        }
        return frames
    }

    public init() {}

    public var placements: [Placement] {
        LayoutKind.allCases.map(Placement.builtIn) + custom.map(Placement.custom)
    }

    public func shortcut(for placement: Placement) -> Shortcut? {
        switch overrides[placement.id] {
        case .assigned(let shortcut): return shortcut
        case .disabled: return nil
        case nil: return placement.defaultShortcut
        }
    }

    public mutating func setShortcut(_ shortcut: Shortcut?, for placement: Placement) {
        overrides[placement.id] = shortcut.map(ShortcutOverride.assigned) ?? .disabled
    }

    public mutating func resetShortcut(for placement: Placement) {
        overrides.removeValue(forKey: placement.id)
    }

    public mutating func removeCustom(id: UUID) {
        custom.removeAll { $0.id == id }
        overrides.removeValue(forKey: id.uuidString)
        stepOverrides?.removeValue(forKey: id.uuidString)
        stepOverrides = stepOverrides?.mapValues { $0.filter { $0 != .placement(id.uuidString) } }
        if stepOverrides?.isEmpty == true { stepOverrides = nil }
    }

    public func validationError(cycle: Shortcut? = nil) -> String? {
        var ids = Set<UUID>()
        for placement in custom {
            guard placement.isValid else {
                return "配置名を入力し、画面内に収まる位置とサイズを指定してください。"
            }
            guard ids.insert(placement.id).inserted else {
                return "カスタム配置が重複しています。"
            }
        }

        var shortcuts = placements.compactMap { placement in
            shortcut(for: placement).map { (title: placement.title, shortcut: $0) }
        }
        if let cycle {
            guard cycle.modifiers & Shortcut.shift == 0 else {
                return "逆順の切り替えに ⇧ Shift を使います。⇧ Shift を含まないキーを選んでください。"
            }
            shortcuts.append(("窓を切り替える", cycle))
            shortcuts.append(("逆順に切り替える", cycle.reversedCycle))
        }
        let supportedModifiers = Shortcut.cmd | Shortcut.control | Shortcut.option | Shortcut.shift
        var assigned: [Binding: String] = [:]
        for (title, shortcut) in shortcuts {
            guard shortcut.hasModifier else { return "「\(title)」には ⌘ Command・⌃ Control・⌥ Option のいずれかを含めてください。" }
            guard shortcut.modifiers & ~supportedModifiers == 0,
                  shortcut.keyCode <= 126, !(54...63).contains(shortcut.keyCode) else {
                return "「\(title)」には使用できないキーが含まれています。"
            }
            let binding = Binding(shortcut)
            guard !binding.isReserved else {
                return "「\(title)」のショートカット \(shortcut.readableDisplay) は既存の操作に使用されています。"
            }
            if let previous = assigned[binding] {
                return "「\(previous)」と「\(title)」のショートカットが重複しています。"
            }
            assigned[binding] = title
        }
        return nil
    }

    public func match(keyCode: UInt32, modifiers: UInt32) -> Placement? {
        placements.first { placement in
            guard let shortcut = shortcut(for: placement) else { return false }
            return shortcut.keyCode == keyCode && shortcut.modifiers == modifiers
        }
    }
}

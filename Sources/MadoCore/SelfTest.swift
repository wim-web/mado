import Foundation
import CoreGraphics

/// 権限なし・オフラインでコアロジックを自己診断する（`Mado --self-test`）。
public enum SelfTest {
    public static func run() -> (ok: Bool, lines: [String]) {
        var lines: [String] = []
        var ok = true
        func check(_ name: String, _ condition: Bool) {
            lines.append("\(condition ? "PASS" : "FAIL") \(name)")
            if !condition { ok = false }
        }

        let visible = CGRect(x: 0, y: 0, width: 1440, height: 875)
        let left = LayoutCalculator.frame(for: .leftHalf, visibleFrame: visible, currentFrame: CGRect(x: 100, y: 100, width: 600, height: 400))
        let right = LayoutCalculator.frame(for: .rightHalf, visibleFrame: visible, currentFrame: left)
        check("left half", left == CGRect(x: 0, y: 0, width: 720, height: 875))
        check("right half fills remainder", right == CGRect(x: 720, y: 0, width: 720, height: 875))
        check("halves cover visible frame", left.union(right) == visible)

        let negative = CGRect(x: -1920, y: -300, width: 1080, height: 1920)
        let top = LayoutCalculator.frame(for: .topHalf, visibleFrame: negative, currentFrame: .zero)
        let bottom = LayoutCalculator.frame(for: .bottomHalf, visibleFrame: negative, currentFrame: .zero)
        check("negative / vertical top half", top == CGRect(x: -1920, y: 660, width: 1080, height: 960))
        check("negative / vertical bottom half", bottom == CGRect(x: -1920, y: -300, width: 1080, height: 960))

        let sixty = LayoutCalculator.frame(for: .left60, visibleFrame: visible, currentFrame: .zero)
        let forty = LayoutCalculator.frame(for: .right40, visibleFrame: visible, currentFrame: .zero)
        check("60% width", sixty.width == 864)
        check("60/40 covers screen", sixty.maxX == forty.minX && sixty.union(forty) == visible)
        check("maximize is not fullscreen rect", LayoutCalculator.frame(for: .maximize, visibleFrame: visible, currentFrame: .zero) == visible)

        let centered = LayoutCalculator.frame(for: .center, visibleFrame: visible, currentFrame: CGRect(x: 0, y: 0, width: 800, height: 600))
        check("center keeps size", centered.width == 800 && centered.height == 600)
        check("center is centered", abs(centered.midX - visible.midX) <= 1 && abs(centered.midY - visible.midY) <= 1)

        let ax = CoordinateConverter.appKitToAX(CGRect(x: 100, y: 200, width: 300, height: 150), primaryHeight: 900)
        check("coordinate conversion", ax == CGRect(x: 100, y: 550, width: 300, height: 150))
        check("coordinate round trip", CoordinateConverter.axToAppKit(ax, primaryHeight: 900) == CGRect(x: 100, y: 200, width: 300, height: 150))

        let displays = [
            DisplayInfo(id: 1, name: "Built-in", frame: CGRect(x: 0, y: 0, width: 1440, height: 900), visibleFrame: CGRect(x: 0, y: 0, width: 1440, height: 875)),
            DisplayInfo(id: 2, name: "External", frame: CGRect(x: 1440, y: 100, width: 2560, height: 1440), visibleFrame: CGRect(x: 1440, y: 100, width: 2560, height: 1400)),
        ]
        let savedWindow = SavedWindow(bundleID: "com.example.editor", appName: "Editor", title: "main.swift", ordinal: 0,
                                      displayID: 2, displayName: "External",
                                      normalizedFrame: CGRect(x: 0.5, y: 0.25, width: 0.5, height: 0.5),
                                      frame: CGRect(x: 2720, y: 460, width: 1280, height: 720))
        let targets = RestorePlanner.plan(windows: [savedWindow], displays: displays)
        check("restore maps normalized frame", targets.first?.frame == CGRect(x: 2720, y: 460, width: 1280, height: 720))
        let single = [displays[0]]
        let clampedTargets = RestorePlanner.plan(windows: [savedWindow], displays: single)
        let clamped = clampedTargets.first?.frame ?? .zero
        check("missing display clamps into existing screen", displays[0].visibleFrame.contains(clamped))
        check("clamp never moves to missing display", clampedTargets.first?.displayID == displays[0].id)

        let candidates = [
            WindowCandidate(bundleID: "com.example.editor", appName: "Editor", title: "other.swift", ordinal: 0),
            WindowCandidate(bundleID: "com.example.editor", appName: "Editor", title: "main.swift", ordinal: 1),
        ]
        let saved = [
            SavedWindow(bundleID: "com.example.editor", appName: "Editor", title: "main.swift", ordinal: 0, displayID: 1, displayName: "Built-in", normalizedFrame: .zero, frame: .zero),
            SavedWindow(bundleID: "com.example.editor", appName: "Editor", title: "other.swift", ordinal: 1, displayID: 1, displayName: "Built-in", normalizedFrame: .zero, frame: .zero),
        ]
        let matches = WindowMatcher.match(saved: saved, candidates: candidates)
        check("matcher pairs by title", matches == [WindowMatch(savedIndex: 0, candidateIndex: 1), WindowMatch(savedIndex: 1, candidateIndex: 0)])

        var undo = UndoHistory()
        let change = FrameChange(identity: WindowIdentity(pid: 42, title: "main.swift", ordinal: 0), frame: CGRect(x: 1, y: 2, width: 3, height: 4))
        undo.push(UndoRecord(title: "左半分", changes: [change]))
        check("undo pops last", undo.pop() == UndoRecord(title: "左半分", changes: [change]))
        check("undo empty", undo.pop() == nil)

        check("default shortcut is not reserved", !Shortcut.defaultShortcut.conflictsWithReserved)
        let ctrlTab = Shortcut(keyCode: 48, modifiers: Shortcut.control, display: "⌃⇥")
        let ctrlCmdRight = Shortcut(keyCode: 124, modifiers: Shortcut.control | Shortcut.cmd, display: "⌃⌘→")
        check("reserved ctrl+tab detected", ctrlTab.conflictsWithReserved)
        check("reserved ctrl+cmd+arrow detected", ctrlCmdRight.conflictsWithReserved)

        return (ok, lines)
    }
}

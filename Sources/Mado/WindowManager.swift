import AppKit
import ApplicationServices
import MadoCore

struct ManagedWindow: Identifiable {
    let identity: WindowIdentity
    let pid: pid_t
    let appName: String
    let bundleID: String
    let title: String
    let frame: CGRect // AppKit global (bottom-left origin)
    let ax: AXUIElement
    let icon: NSImage?
    let isMinimized: Bool
    let isFullScreen: Bool
    let canMove: Bool
    let canResize: Bool

    var id: String { "\(identity.pid)|\(identity.title)|\(identity.ordinal)" }
    var displayTitle: String { title.isEmpty ? "（タイトルなし）" : title }

    var blockingReason: String? {
        if isMinimized { return "最小化されているため操作できません" }
        if isFullScreen { return "フルスクリーン表示中のため操作できません" }
        if !canMove || !canResize { return "この窓は移動・サイズ変更に対応していません" }
        return nil
    }
    var isMovable: Bool { blockingReason == nil }
}

enum WindowError: LocalizedError {
    case notMovable(String)
    case axFailure(String)
    case closed

    var errorDescription: String? {
        switch self {
        case .notMovable(let reason): return reason
        case .axFailure(let message): return message
        case .closed: return "窓はすでに閉じられています"
        }
    }
}

enum WindowManager {
    static var isAccessibilityTrusted: Bool { AXIsProcessTrusted() }

    static func requestAccessibilityPrompt() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        let options = [key: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    static func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    static func primaryHeight() -> CGFloat {
        NSScreen.screens.first?.frame.height ?? 0
    }

    static func displays() -> [DisplayInfo] {
        NSScreen.screens.map { screen in
            let id = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
            return DisplayInfo(id: id, name: screen.localizedName, frame: screen.frame, visibleFrame: screen.visibleFrame)
        }
    }

    static func display(containing frame: CGRect, in displays: [DisplayInfo]? = nil) -> DisplayInfo? {
        let list = displays ?? Self.displays()
        guard !list.isEmpty else { return nil }
        let best = list.max { a, b in
            let ia = a.frame.intersection(frame)
            let ib = b.frame.intersection(frame)
            let aa = ia.isNull ? 0 : ia.width * ia.height
            let ab = ib.isNull ? 0 : ib.width * ib.height
            return aa < ab
        }
        if let best, best.frame.intersects(frame) { return best }
        // 画面外なら最も近い画面
        let c = CGPoint(x: frame.midX, y: frame.midY)
        return list.min { a, b in
            hypot(a.frame.midX - c.x, a.frame.midY - c.y) < hypot(b.frame.midX - c.x, b.frame.midY - c.y)
        }
    }

    private static func axValue(_ el: AXUIElement, _ attr: String) -> CFTypeRef? {
        var value: CFTypeRef?
        let err = AXUIElementCopyAttributeValue(el, attr as CFString, &value)
        return err == .success ? value : nil
    }

    private static func axString(_ el: AXUIElement, _ attr: String) -> String {
        (axValue(el, attr) as? String) ?? ""
    }

    private static func axBool(_ el: AXUIElement, _ attr: String) -> Bool {
        (axValue(el, attr) as? Bool) ?? false
    }

    static func focusFrame(of window: ManagedWindow) -> CGRect? {
        guard !axBool(window.ax, kAXMinimizedAttribute), !axBool(window.ax, "AXFullScreen") else { return nil }
        return axFrame(window.ax)
    }

    private static func axFrame(_ el: AXUIElement) -> CGRect? {
        guard let pVal = axValue(el, kAXPositionAttribute), CFGetTypeID(pVal) == AXValueGetTypeID(),
              let sVal = axValue(el, kAXSizeAttribute), CFGetTypeID(sVal) == AXValueGetTypeID() else { return nil }
        var p = CGPoint.zero
        var s = CGSize.zero
        AXValueGetValue(pVal as! AXValue, .cgPoint, &p)
        AXValueGetValue(sVal as! AXValue, .cgSize, &s)
        guard s.width > 1, s.height > 1 else { return nil }
        return CoordinateConverter.axToAppKit(CGRect(origin: p, size: s), primaryHeight: primaryHeight())
    }

    private static func isSettable(_ el: AXUIElement, _ attr: String) -> Bool {
        var settable = DarwinBoolean(false)
        let err = AXUIElementIsAttributeSettable(el, attr as CFString, &settable)
        return err == .success && settable.boolValue
    }

    /// 現在の通常ウィンドウを列挙する。Mado 自身・デスクトップ・Dock 等は除外。
    static func enumerateWindows() -> [ManagedWindow] {
        guard isAccessibilityTrusted else { return [] }
        let ownPID = getpid()
        let ownBundle = Bundle.main.bundleIdentifier
        var result: [ManagedWindow] = []

        for app in NSWorkspace.shared.runningApplications {
            guard app.activationPolicy == .regular, app.processIdentifier != ownPID, !app.isTerminated else { continue }
            let pid = app.processIdentifier
            let bundleID = app.bundleIdentifier ?? ""
            if let ownBundle, bundleID == ownBundle { continue }
            let axApp = AXUIElementCreateApplication(pid)
            AXUIElementSetMessagingTimeout(axApp, 0.3)
            guard let rawWindows = axValue(axApp, kAXWindowsAttribute) as? [AXUIElement] else { continue }
            var titleCounts: [String: Int] = [:]
            for axWin in rawWindows {
                let role = axString(axWin, kAXRoleAttribute)
                guard role == kAXWindowRole || role.isEmpty else { continue }
                let subrole = axString(axWin, kAXSubroleAttribute)
                if !subrole.isEmpty && subrole != kAXStandardWindowSubrole && subrole != "AXDialog" { continue }
                let title = axString(axWin, kAXTitleAttribute)
                let ordinal = titleCounts[title, default: 0]
                titleCounts[title] = ordinal + 1
                let minimized = axBool(axWin, kAXMinimizedAttribute)
                let fullScreen = axBool(axWin, "AXFullScreen")
                guard let frame = axFrame(axWin) else {
                    if minimized { continue }
                    continue
                }
                // 極端に小さいウィンドウ（ツールチップ等）は除外
                guard frame.width >= 60, frame.height >= 40 else { continue }
                let canMove = isSettable(axWin, kAXPositionAttribute)
                let canResize = isSettable(axWin, kAXSizeAttribute)
                let identity = WindowIdentity(pid: pid, title: title, ordinal: ordinal)
                result.append(ManagedWindow(
                    identity: identity,
                    pid: pid,
                    appName: app.localizedName ?? bundleID,
                    bundleID: bundleID,
                    title: title,
                    frame: frame,
                    ax: axWin,
                    icon: app.icon,
                    isMinimized: minimized,
                    isFullScreen: fullScreen,
                    canMove: canMove,
                    canResize: canResize
                ))
            }
        }
        return result.sorted {
            if $0.appName != $1.appName { return $0.appName.localizedCaseInsensitiveCompare($1.appName) == .orderedAscending }
            if $0.title != $1.title { return $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
            return $0.identity.ordinal < $1.identity.ordinal
        }
    }

    static func findWindow(_ identity: WindowIdentity) -> ManagedWindow? {
        enumerateWindows().first { $0.identity == identity }
    }

    private static func close(_ actual: CGRect, _ target: CGRect, tolerance: CGFloat = 6) -> Bool {
        abs(actual.minX - target.minX) <= tolerance &&
        abs(actual.minY - target.minY) <= tolerance &&
        abs(actual.width - target.width) <= tolerance &&
        abs(actual.height - target.height) <= tolerance
    }

    /// ウィンドウを AppKit 座標の矩形へ移動・リサイズする。不可なら理由付きで throw。
    static func setFrame(_ target: CGRect, for window: ManagedWindow) throws {
        if let reason = window.blockingReason { throw WindowError.notMovable(reason) }
        guard isAccessibilityTrusted else { throw WindowError.notMovable("アクセシビリティの許可がありません") }
        let axRect = CoordinateConverter.appKitToAX(target, primaryHeight: primaryHeight())
        var point = axRect.origin
        var size = axRect.size
        guard let pVal = AXValueCreate(.cgPoint, &point), let sVal = AXValueCreate(.cgSize, &size) else {
            throw WindowError.axFailure("配置計算に失敗しました")
        }
        // サイズ → 位置。ウィンドウによっては順序や再試行が必要。
        let eSize = AXUIElementSetAttributeValue(window.ax, kAXSizeAttribute as CFString, sVal)
        let ePos = AXUIElementSetAttributeValue(window.ax, kAXPositionAttribute as CFString, pVal)
        if eSize != .success || ePos != .success {
            let ePos2 = AXUIElementSetAttributeValue(window.ax, kAXPositionAttribute as CFString, pVal)
            let eSize2 = AXUIElementSetAttributeValue(window.ax, kAXSizeAttribute as CFString, sVal)
            if ePos2 != .success || eSize2 != .success {
                throw WindowError.axFailure("この窓は位置またはサイズの変更を拒否しました")
            }
        }
        guard let after = axFrame(window.ax) else {
            throw WindowError.axFailure("窓の位置を確認できませんでした")
        }
        if !close(after, target) {
            // 位置ずれを補正（最小サイズ制約などでサイズが異なる場合は位置だけ合わせる）
            _ = AXUIElementSetAttributeValue(window.ax, kAXPositionAttribute as CFString, pVal)
            if let retry = axFrame(window.ax) {
                if !close(retry, target) {
                    // アプリ側の最小サイズ制約でサイズが違うだけなら許容する
                    let sizeOK = abs(retry.width - target.width) <= 6 && abs(retry.height - target.height) <= 6
                    let posOK = abs(retry.minX - target.minX) <= 6 && abs(retry.minY - target.minY) <= 6
                    if !(posOK && (sizeOK || retry.width >= target.width - 6 || retry.height >= target.height - 6)) {
                        throw WindowError.axFailure("この窓は指定した位置・サイズに移動できませんでした")
                    }
                }
            }
        }
    }

    /// 窓を前面へ。最小化されていれば戻す。
    static func raise(_ window: ManagedWindow) {
        if window.isMinimized {
            _ = AXUIElementSetAttributeValue(window.ax, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
        }
        if let app = NSRunningApplication(processIdentifier: window.pid) {
            app.activate(options: [.activateAllWindows])
        }
        AXUIElementPerformAction(window.ax, kAXRaiseAction as CFString)
        let axApp = AXUIElementCreateApplication(window.pid)
        _ = AXUIElementSetAttributeValue(axApp, kAXFrontmostAttribute as CFString, kCFBooleanTrue)
    }

    /// 最新の一覧から同じ識別子の窓を再取得する（配置後の frame 更新・閉じた窓の検出）。
    static func refreshed(_ window: ManagedWindow, in list: [ManagedWindow]) -> ManagedWindow? {
        list.first { $0.identity == window.identity }
    }
}

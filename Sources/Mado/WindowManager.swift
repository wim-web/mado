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
    var accessibilityOrder: Int = 0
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
    struct ApplicationSnapshot {
        let pid: pid_t
        let name: String
        let bundleID: String
        let icon: NSImage?

        fileprivate init(_ app: NSRunningApplication) {
            pid = app.processIdentifier
            bundleID = app.bundleIdentifier ?? ""
            name = app.localizedName ?? bundleID
            icon = app.icon
        }
    }

    static var isAccessibilityTrusted: Bool { AXIsProcessTrusted() }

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
        return axFrame(window.ax, primaryHeight: primaryHeight())
    }

    private static func axFrame(_ el: AXUIElement, primaryHeight: CGFloat) -> CGRect? {
        guard let pVal = axValue(el, kAXPositionAttribute), CFGetTypeID(pVal) == AXValueGetTypeID(),
              let sVal = axValue(el, kAXSizeAttribute), CFGetTypeID(sVal) == AXValueGetTypeID() else { return nil }
        var p = CGPoint.zero
        var s = CGSize.zero
        AXValueGetValue(pVal as! AXValue, .cgPoint, &p)
        AXValueGetValue(sVal as! AXValue, .cgSize, &s)
        guard s.width > 1, s.height > 1 else { return nil }
        return CoordinateConverter.axToAppKit(CGRect(origin: p, size: s), primaryHeight: primaryHeight)
    }

    private static func isSettable(_ el: AXUIElement, _ attr: String) -> Bool {
        var settable = DarwinBoolean(false)
        let err = AXUIElementIsAttributeSettable(el, attr as CFString, &settable)
        return err == .success && settable.boolValue
    }

    private static func isExternal(_ app: NSRunningApplication) -> Bool {
        guard !app.isTerminated, app.processIdentifier != getpid() else { return false }
        if let ownBundle = Bundle.main.bundleIdentifier, ownBundle == app.bundleIdentifier { return false }
        return true
    }

    private static func windows(of app: ApplicationSnapshot, axApp: AXUIElement, primaryHeight: CGFloat,
                                matching target: AXUIElement? = nil) -> [ManagedWindow] {
        guard let rawWindows = axValue(axApp, kAXWindowsAttribute) as? [AXUIElement] else { return [] }
        var result: [ManagedWindow] = []
        var titleCounts: [String: Int] = [:]
        for (order, axWin) in rawWindows.enumerated() {
            if Task.isCancelled { break }
            let role = axString(axWin, kAXRoleAttribute)
            guard role == kAXWindowRole || role.isEmpty else { continue }
            let subrole = axString(axWin, kAXSubroleAttribute)
            guard subrole.isEmpty || subrole == kAXStandardWindowSubrole || subrole == kAXDialogSubrole else { continue }
            let title = axString(axWin, kAXTitleAttribute)
            let ordinal = titleCounts[title, default: 0]
            titleCounts[title] = ordinal + 1
            if let target, !CFEqual(axWin, target) { continue }
            guard let frame = axFrame(axWin, primaryHeight: primaryHeight), frame.width >= 60, frame.height >= 40 else { continue }
            result.append(ManagedWindow(
                identity: WindowIdentity(pid: app.pid, title: title, ordinal: ordinal),
                pid: app.pid,
                appName: app.name,
                bundleID: app.bundleID,
                title: title,
                frame: frame,
                ax: axWin,
                accessibilityOrder: order,
                icon: app.icon,
                isMinimized: axBool(axWin, kAXMinimizedAttribute),
                isFullScreen: axBool(axWin, "AXFullScreen"),
                canMove: isSettable(axWin, kAXPositionAttribute),
                canResize: isSettable(axWin, kAXSizeAttribute)
            ))
            if target != nil { break }
        }
        return result
    }

    static func focusedWindow() -> ManagedWindow? {
        guard isAccessibilityTrusted,
              let focusedApp = axValue(AXUIElementCreateSystemWide(), kAXFocusedApplicationAttribute),
              CFGetTypeID(focusedApp) == AXUIElementGetTypeID() else { return nil }
        let axApp = focusedApp as! AXUIElement
        var pid: pid_t = 0
        guard AXUIElementGetPid(axApp, &pid) == .success,
              let app = NSRunningApplication(processIdentifier: pid), isExternal(app) else { return nil }
        AXUIElementSetMessagingTimeout(axApp, 0.3)
        guard let focused = focusedElement(of: axApp) else { return nil }
        return windows(of: ApplicationSnapshot(app), axApp: axApp, primaryHeight: primaryHeight(),
                       matching: focused).first
    }

    private static func focusedElement(of app: AXUIElement) -> AXUIElement? {
        guard let window = axValue(app, kAXFocusedWindowAttribute),
              CFGetTypeID(window) == AXUIElementGetTypeID() else { return nil }
        return (window as! AXUIElement)
    }

    static func applicationSnapshots(visiblePIDs: Set<pid_t>? = nil) -> [ApplicationSnapshot] {
        NSWorkspace.shared.runningApplications.compactMap { app in
            guard app.activationPolicy == .regular, isExternal(app) else { return nil }
            if let visiblePIDs, app.isHidden || !visiblePIDs.contains(app.processIdentifier) { return nil }
            return ApplicationSnapshot(app)
        }
    }

    static func accessibilitySnapshot(apps: [ApplicationSnapshot], focusedPID: pid_t?, primaryHeight: CGFloat)
        -> (windows: [ManagedWindow], focused: ManagedWindow?) {
        var windows: [ManagedWindow] = []
        var focused: ManagedWindow?
        for app in apps {
            if Task.isCancelled { break }
            let axApp = AXUIElementCreateApplication(app.pid)
            AXUIElementSetMessagingTimeout(axApp, 0.3)
            let focusedElement = app.pid == focusedPID ? Self.focusedElement(of: axApp) : nil
            let appWindows = Self.windows(of: app, axApp: axApp, primaryHeight: primaryHeight)
            if let focusedElement {
                focused = appWindows.first { CFEqual($0.ax, focusedElement) }
            }
            windows.append(contentsOf: appWindows)
        }
        return (windows, focused)
    }

    /// 現在の通常ウィンドウを列挙する。Mado 自身・デスクトップ・Dock 等は除外。
    static func enumerateWindows() -> [ManagedWindow] {
        guard isAccessibilityTrusted else { return [] }
        let result = accessibilitySnapshot(apps: applicationSnapshots(), focusedPID: nil, primaryHeight: primaryHeight()).windows
        return result.sorted {
            if $0.appName != $1.appName { return $0.appName.localizedCaseInsensitiveCompare($1.appName) == .orderedAscending }
            if $0.title != $1.title { return $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
            return $0.identity.ordinal < $1.identity.ordinal
        }
    }

    static func initialSwitchIndex(in windows: [ManagedWindow], focused: ManagedWindow?) -> Int? {
        let focusedIndex = focused.flatMap { current in windows.firstIndex { CFEqual($0.ax, current.ax) } }
        guard !windows.isEmpty,
              let stack = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
                as? [[String: Any]] else { return focusedIndex }

        let height = primaryHeight()
        let frontToBack = stack.compactMap { info -> SwitcherWindowBounds? in
            guard (info[kCGWindowLayer as String] as? NSNumber)?.intValue == 0,
                  let pid = info[kCGWindowOwnerPID as String] as? NSNumber,
                  let bounds = info[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: bounds) else { return nil }
            return SwitcherWindowBounds(pid: pid.int32Value, frame: CoordinateConverter.axToAppKit(rect, primaryHeight: height))
        }
        let hiddenPIDs = Set(NSWorkspace.shared.runningApplications.filter(\.isHidden).map(\.processIdentifier))
        let candidates = windows.map { window -> SwitcherWindowBounds? in
            guard !window.isMinimized, !hiddenPIDs.contains(window.pid) else { return nil }
            return SwitcherWindowBounds(pid: window.pid, frame: window.frame)
        }
        let screen = focused.flatMap { display(containing: $0.frame)?.frame } ?? NSScreen.main?.frame
        return SwitcherWindowBounds.initialIndex(in: candidates, frontToBack: frontToBack,
                                                focusedIndex: focusedIndex, preferredScreen: screen)
    }

    static func findWindow(_ identity: WindowIdentity) -> ManagedWindow? {
        enumerateWindows().first { $0.identity == identity }
    }

    @MainActor
    private static func waitUntil(_ predicate: () -> Bool) async throws -> Bool {
        let deadline = ProcessInfo.processInfo.systemUptime + 0.6
        while !predicate() {
            if ProcessInfo.processInfo.systemUptime >= deadline { return false }
            try await Task.sleep(nanoseconds: 25_000_000)
        }
        return true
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
        do {
            try FrameAdjustment.apply(target: target, read: { axFrame(window.ax, primaryHeight: primaryHeight()) }) { step in
                let attribute = step == .position ? kAXPositionAttribute : kAXSizeAttribute
                let value = step == .position ? pVal : sVal
                return AXUIElementSetAttributeValue(window.ax, attribute as CFString, value) == .success
            }
        } catch FrameAdjustment.Failure.closed {
            throw WindowError.closed
        } catch FrameAdjustment.Failure.rejected {
            throw WindowError.axFailure("この窓は位置またはサイズの変更を拒否しました")
        } catch {
            throw WindowError.axFailure("この窓は指定した位置・サイズに移動できませんでした")
        }
    }

    /// 窓を前面へ。最小化されていれば戻す。
    @MainActor
    static func raise(_ window: ManagedWindow) async throws {
        guard isAccessibilityTrusted else { throw WindowError.notMovable("アクセシビリティの許可がありません") }
        guard let app = NSRunningApplication(processIdentifier: window.pid), !app.isTerminated,
              axValue(window.ax, kAXRoleAttribute) != nil else { throw WindowError.closed }
        let axApp = AXUIElementCreateApplication(window.pid)
        AXUIElementSetMessagingTimeout(axApp, 0.3)
        if app.isHidden { app.unhide() }
        if axBool(window.ax, kAXMinimizedAttribute) {
            guard AXUIElementSetAttributeValue(window.ax, kAXMinimizedAttribute as CFString, kCFBooleanFalse) == .success else {
                throw WindowError.axFailure("最小化された窓を元に戻せませんでした")
            }
        }

        _ = AXUIElementSetAttributeValue(window.ax, kAXMainAttribute as CFString, kCFBooleanTrue)
        if #available(macOS 14, *), NSApp.isActive {
            NSApp.yieldActivation(to: app)
            app.activate(from: .current, options: [])
        } else {
            app.activate(options: [])
        }
        _ = AXUIElementSetAttributeValue(axApp, kAXFrontmostAttribute as CFString, kCFBooleanTrue)
        guard try await waitUntil({ axBool(axApp, kAXFrontmostAttribute) }) else {
            throw WindowError.axFailure("選んだアプリを前面にできませんでした")
        }
        _ = AXUIElementSetAttributeValue(axApp, kAXFocusedWindowAttribute as CFString, window.ax)
        _ = AXUIElementPerformAction(window.ax, kAXRaiseAction as CFString)
        guard try await waitUntil({
            guard let focused = axValue(axApp, kAXFocusedWindowAttribute) else { return false }
            return CFEqual(focused, window.ax)
        }) else { throw WindowError.axFailure("選んだ窓にフォーカスを移せませんでした") }
    }
}

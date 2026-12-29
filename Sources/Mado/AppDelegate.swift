import AppKit
import Combine
import SwiftUI
import MadoCore

final class LayoutStore {
    private(set) var layouts: [SavedLayout] = []
    private let fileURL: URL

    init() {
        let fm = FileManager.default
        let base = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        let dir = base.appendingPathComponent("Mado", isDirectory: true)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        fileURL = dir.appendingPathComponent("layouts.json")
        if let data = try? Data(contentsOf: fileURL),
           let decoded = try? JSONDecoder().decode([SavedLayout].self, from: data) {
            layouts = decoded
        }
    }

    func layouts(for signature: String) -> [SavedLayout] {
        layouts.filter { $0.displaySignature == signature }.sorted { $0.savedAt > $1.savedAt }
    }

    func layout(named name: String, signature: String) -> SavedLayout? {
        layouts.first { $0.name == name && $0.displaySignature == signature }
    }

    func save(_ layout: SavedLayout) {
        layouts.removeAll { $0.name == layout.name && $0.displaySignature == layout.displaySignature }
        layouts.append(layout)
        persist()
    }

    func delete(name: String, signature: String) {
        layouts.removeAll { $0.name == name && $0.displaySignature == signature }
        persist()
    }

    private func persist() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(layouts) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate, NSMenuItemValidation {
    private var statusItem: NSStatusItem!
    private let updater = AppUpdater()
    private var updateSubscription: AnyCancellable?
    private var panel: SwitcherPanel?
    private var model: SwitcherModel?
    private var keyMonitor: Any?
    private var onboardingWindow: NSWindow?
    private var prefsWindow: NSWindow?
    private var prefsModel: PrefsModel?
    private let hotKeys = HotKeyManager()
    private var shortcut: Shortcut = .defaultShortcut
    private let layoutStore = LayoutStore()
    private var undoHistory = UndoHistory()
    private var lastWindowIdentity: WindowIdentity?
    private var autoRestore = false
    private var lastLayouts: [String: String] = [:] {
        didSet { defaults.set(lastLayouts, forKey: "lastLayouts") }
    }
    private var pendingScreenRestore: DispatchWorkItem?
    private var hotKeyError: String?
    private let focusDimmer = FocusDimmer()
    private var focusEscMonitor: Any?
    private var focusTimer: Timer?

    private let defaults = UserDefaults.standard

    func applicationDidFinishLaunching(_ notification: Notification) {
        loadPreferences()
        setupMenus()
        setupStatusItem()
        let err = applyShortcut(shortcut, persist: false)
        if err != nil {
            // 保存済みショートカットが使えない場合は既定へフォールバック
            let fallback = Shortcut.defaultShortcut
            let e2 = applyShortcut(fallback, persist: true)
            hotKeyError = e2 ?? "保存されていたショートカットが使用できないため、既定の \(fallback.display) に戻しました。"
        }
        NotificationCenter.default.addObserver(self, selector: #selector(screensChanged), name: NSApplication.didChangeScreenParametersNotification, object: nil)
        updateSubscription = updater.$hasUpdate.removeDuplicates().sink { [weak self] available in
            self?.updateStatusButton(hasUpdate: available)
        }
        updater.start()
        DispatchQueue.main.async { [weak self] in self?.showMainWindow() }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showMainWindow()
        return false
    }

    private func showMainWindow() {
        guard !focusDimmer.isActive else { return }
        if let window = NSApp.modalWindow ?? panel ?? onboardingWindow ?? prefsWindow {
            NSApp.activate(ignoringOtherApps: true)
            if window.isMiniaturized { window.deminiaturize(nil) }
            window.makeKeyAndOrderFront(nil)
        } else if !defaults.bool(forKey: "hasSeenOnboarding") || !WindowManager.isAccessibilityTrusted {
            defaults.set(true, forKey: "hasSeenOnboarding")
            showOnboarding()
        } else {
            openSwitcher()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        AccessibilityPermissionGuide.shared.dismiss()
        updateSubscription?.cancel()
        updater.shutdown()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    // MARK: - Preferences

    private func loadPreferences() {
        if let data = defaults.data(forKey: "shortcut"), let s = try? JSONDecoder().decode(Shortcut.self, from: data) {
            shortcut = s
        }
        autoRestore = defaults.bool(forKey: "autoRestore")
        lastLayouts = defaults.dictionary(forKey: "lastLayouts") as? [String: String] ?? [:]
    }

    private func saveShortcut() {
        if let data = try? JSONEncoder().encode(shortcut) {
            defaults.set(data, forKey: "shortcut")
        }
    }

    // MARK: - Menus

    private func setupStatusItem() {
        if statusItem == nil {
            statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
            let image = NSImage(systemSymbolName: "rectangle.split.2x2", accessibilityDescription: "Mado")
            image?.isTemplate = true
            statusItem.button?.image = image
        }
        updateStatusButton(hasUpdate: updater.hasUpdate)
        statusItem.menu = buildStatusMenu()
    }

    private func updateStatusButton(hasUpdate: Bool) {
        guard let button = statusItem.button else { return }
        let availability = hasUpdate ? " — アップデートあり" : ""
        statusItem.length = hasUpdate ? NSStatusItem.variableLength : NSStatusItem.squareLength
        button.imagePosition = hasUpdate ? .imageLeading : .imageOnly
        button.title = hasUpdate ? " •" : ""
        button.toolTip = "Mado — ウィンドウの選択と配置（\(shortcut.display)）\(availability)"
        button.setAccessibilityLabel("Mado\(availability)")
    }

    private func setupMenus() {
        let main = NSMenu()
        // アプリケーションメニュー
        let appItem = NSMenuItem()
        let appMenu = NSMenu(title: "Mado")
        appMenu.delegate = self
        appMenu.addItem(menuItem("Mado について", #selector(showAbout)))
        appMenu.addItem(menuItem(updater.status, #selector(checkForUpdates)))
        appMenu.addItem(.separator())
        appMenu.addItem(menuItem("権限と使い方…", #selector(showOnboarding)))
        appMenu.addItem(menuItem("設定…", #selector(showPreferences), key: ","))
        appMenu.addItem(.separator())
        appMenu.addItem(menuItem("Mado を終了", #selector(quit), key: "q"))
        appItem.submenu = appMenu
        main.addItem(appItem)

        let windowItem = NSMenuItem()
        windowItem.submenu = buildWindowMenu()
        main.addItem(windowItem)

        let layoutItem = NSMenuItem()
        layoutItem.submenu = buildLayoutMenu()
        main.addItem(layoutItem)

        NSApp.mainMenu = main
    }

    private func buildStatusMenu() -> NSMenu {
        let menu = NSMenu()
        menu.delegate = self
        menu.addItem(menuItem("ウィンドウを選ぶ…  (\(shortcut.display))", #selector(openSwitcherAction)))
        menu.addItem(.separator())
        let windowItem = NSMenuItem(title: "ウィンドウ", action: nil, keyEquivalent: "")
        windowItem.submenu = buildWindowMenu(includeOpen: false)
        menu.addItem(windowItem)
        let layoutItem = NSMenuItem(title: "レイアウト", action: nil, keyEquivalent: "")
        layoutItem.submenu = buildLayoutMenu()
        menu.addItem(layoutItem)
        menu.addItem(.separator())
        menu.addItem(menuItem("権限と使い方…", #selector(showOnboarding)))
        menu.addItem(menuItem("設定…", #selector(showPreferences), key: ","))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Mado \(updater.version)", action: nil, keyEquivalent: ""))
        menu.addItem(menuItem(updater.status, #selector(checkForUpdates)))
        menu.addItem(.separator())
        menu.addItem(menuItem("Mado を終了", #selector(quit), key: "q"))
        return menu
    }

    private func menuItem(_ title: String, _ action: Selector, key: String = "", modifiers: NSEvent.ModifierFlags = [.command]) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        if !key.isEmpty { item.keyEquivalentModifierMask = modifiers }
        return item
    }

    private func buildWindowMenu(includeOpen: Bool = true) -> NSMenu {
        let menu = NSMenu(title: "ウィンドウ")
        if includeOpen {
            menu.addItem(menuItem("ウィンドウを選ぶ…  (\(shortcut.display))", #selector(openSwitcherAction)))
        }
        menu.addItem(menuItem("2つの窓を入れ替える…", #selector(openSwitcherForSwap)))
        menu.addItem(.separator())
        let lastItem = NSMenuItem(title: "直前の窓", action: nil, keyEquivalent: "")
        let lastMenu = NSMenu(title: "直前の窓")
        for kind in LayoutKind.allCases {
            let item = menuItem("\(kind.title)  (\(kind.keyHint))", #selector(applyLayoutToLast(_:)))
            item.representedObject = kind.rawValue
            lastMenu.addItem(item)
        }
        lastMenu.addItem(.separator())
        let prev = menuItem("前の画面へ", #selector(moveLastToPreviousDisplay))
        lastMenu.addItem(prev)
        let next = menuItem("隣の画面へ", #selector(moveLastToNextDisplay))
        lastMenu.addItem(next)
        lastItem.submenu = lastMenu
        menu.addItem(lastItem)
        menu.addItem(menuItem("直前の窓にフォーカス（他を暗く）", #selector(focusLastWindowAction)))
        menu.addItem(menuItem("フォーカスを解除", #selector(endFocusAction)))
        menu.addItem(.separator())
        menu.addItem(menuItem("最後の操作を取り消す", #selector(undoAction), key: "z"))
        return menu
    }

    private func buildLayoutMenu() -> NSMenu {
        let menu = NSMenu(title: "レイアウト")
        menu.addItem(menuItem("現在の配置を保存…", #selector(saveLayoutAction), key: "s"))
        menu.addItem(.separator())
        let savedItem = NSMenuItem(title: "保存したレイアウト", action: nil, keyEquivalent: "")
        let sub = NSMenu(title: "保存したレイアウト")
        sub.identifier = NSUserInterfaceItemIdentifier("layoutsMenu")
        sub.delegate = self
        savedItem.submenu = sub
        menu.addItem(savedItem)
        return menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        guard menu.identifier == NSUserInterfaceItemIdentifier("layoutsMenu") else {
            menu.items.first { $0.action == #selector(checkForUpdates) }?.title = updater.status
            return
        }
        menu.removeAllItems()
        let layouts = layoutStore.layouts(for: currentSignature())
        if layouts.isEmpty {
            let item = NSMenuItem(title: "この画面構成のレイアウトはありません", action: nil, keyEquivalent: "")
            item.isEnabled = false
            menu.addItem(item)
            return
        }
        for layout in layouts {
            let restore = menuItem("復元: \(layout.name)（\(layout.windows.count) 窓）", #selector(restoreLayoutFromMenu(_:)))
            restore.representedObject = layout.name
            menu.addItem(restore)
            let del = menuItem("削除: \(layout.name)", #selector(deleteLayoutFromMenu(_:)))
            del.representedObject = layout.name
            menu.addItem(del)
        }
    }

    // MARK: - Hot key

    @discardableResult
    private func applyShortcut(_ new: Shortcut, persist: Bool) -> String? {
        let previous = shortcut
        let status = hotKeys.register(keyCode: new.keyCode, modifiers: new.modifiers) { [weak self] in
            DispatchQueue.main.async { self?.hotKeyPressed() }
        }
        if status != noErr {
            _ = hotKeys.register(keyCode: previous.keyCode, modifiers: previous.modifiers) { [weak self] in
                DispatchQueue.main.async { self?.hotKeyPressed() }
            }
            return "このショートカットは他のアプリまたはシステムで使用されています（コード \(status)）。別の組み合わせを選んでください。"
        }
        shortcut = new
        hotKeyError = nil
        if persist { saveShortcut() }
        setupMenus()
        setupStatusItem()
        return nil
    }

    // MARK: - Onboarding / Preferences

    @objc private func checkForUpdates() {
        guard !updater.isBusy else { return }
        closeSwitcher()
        endFocus()
        DispatchQueue.main.async { [weak self] in self?.updater.check() }
    }

    @objc private func showAbout() {
        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontStandardAboutPanel(options: [
            .applicationName: "Mado",
            .applicationVersion: updater.version,
            .credits: NSAttributedString(string: "ウィンドウの選択と配置")
        ])
    }

    @objc private func showOnboarding() {
        if onboardingWindow == nil {
            let win = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 620, height: 540),
                               styleMask: [.titled, .closable, .miniaturizable],
                               backing: .buffered, defer: false)
            win.title = "Mado へようこそ"
            win.isReleasedWhenClosed = false
            win.delegate = self
            win.contentViewController = NSHostingController(rootView: OnboardingView(onClose: { [weak win] in win?.close() }))
            win.center()
            onboardingWindow = win
        }
        NSApp.activate(ignoringOtherApps: true)
        onboardingWindow?.makeKeyAndOrderFront(nil)
    }

    @objc private func showPreferences() {
        if prefsWindow == nil {
            let pm = PrefsModel(shortcut: shortcut, autoRestore: autoRestore)
            pm.onTryShortcut = { [weak self] candidate in self?.applyShortcut(candidate, persist: true) }
            pm.onAutoRestoreChange = { [weak self] value in
                guard let self else { return }
                self.autoRestore = value
                self.defaults.set(value, forKey: "autoRestore")
            }
            prefsModel = pm
            let win = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 560, height: 390),
                               styleMask: [.titled, .closable],
                               backing: .buffered, defer: false)
            win.title = "Mado の設定"
            win.isReleasedWhenClosed = false
            win.delegate = self
            win.contentViewController = NSHostingController(rootView: PreferencesView(model: pm))
            win.center()
            prefsWindow = win
        }
        NSApp.activate(ignoringOtherApps: true)
        prefsWindow?.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        guard let win = notification.object as? NSWindow else { return }
        if win === prefsWindow {
            prefsModel?.stopRecording()
            prefsModel = nil
            prefsWindow = nil
        } else if win === onboardingWindow {
            onboardingWindow = nil
        }
    }

    // MARK: - Switcher

    /// グローバルショートカット: フォーカス中なら解除、そうでなければ一覧を開く。
    private func hotKeyPressed() {
        if focusDimmer.isActive {
            endFocus()
        } else {
            openSwitcher()
        }
    }

    @objc private func openSwitcherAction() {
        if focusDimmer.isActive { endFocus() }
        openSwitcher()
    }
    @objc private func openSwitcherForSwap() { openSwitcher(hint: "入れ替える2つの窓を選び、⌃⌥X を押すか「入れ替え元にする」→ もう一方で「入れ替える」を押してください。", swapMode: true) }

    private func openSwitcher(hint: String = "", swapMode: Bool = false) {
        if focusDimmer.isActive { endFocus() }
        if let panel, panel.isVisible {
            if swapMode { model?.hint = hint }
            panel.makeKeyAndOrderFront(nil)
            return
        }
        let m = SwitcherModel()
        m.hint = hint
        m.onClose = { [weak self] in self?.closeSwitcher() }
        m.onOpenSettings = { [weak self] permission in
            self?.closeSwitcher()
            AccessibilityPermissionGuide.shared.openSettings(for: permission)
        }
        m.onRefresh = { [weak self] in
            self?.model?.reload()
            self?.model?.setStatus("権限を再確認しました")
        }
        m.onRaise = { [weak self] w in
            self?.closeSwitcher()
            WindowManager.raise(w)
        }
        m.onLayout = { [weak self] kind, w in
            self?.applyLayout(kind, to: w, keepOpen: true)
        }
        m.onSwap = { [weak self] a, b in
            self?.swapWindows(a, b, keepOpen: true)
        }
        m.onUndo = { [weak self] in
            self?.undoLast(keepOpen: true)
        }
        m.onNextDisplay = { [weak self] w, direction in
            self?.moveToAdjacentDisplay(w, direction: direction, keepOpen: true)
        }
        m.onFocus = { [weak self] w in
            self?.startFocus(on: w)
        }
        m.reload()
        if swapMode && m.windows.count < 2 {
            m.setStatus("入れ替えには2つ以上の操作可能な窓が必要です", error: true)
        }

        let hosting = NSHostingView(rootView: SwitcherView(model: m))
        hosting.frame = NSRect(x: 0, y: 0, width: 880, height: 580)

        let p = SwitcherPanel(contentRect: NSRect(x: 0, y: 0, width: 880, height: 580),
                              styleMask: [.borderless],
                              backing: .buffered, defer: false)
        p.isFloatingPanel = true
        p.level = .floating
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.hidesOnDeactivate = false
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        p.isMovableByWindowBackground = true
        p.becomesKeyOnlyIfNeeded = false
        p.contentView = hosting
        p.setFrameOrigin(originForPanel(size: p.frame.size))
        panel = p
        model = m

        NSApp.activate(ignoringOtherApps: true)
        p.makeKeyAndOrderFront(nil)
        installKeyMonitor()
    }

    private func originForPanel(size: NSSize) -> NSPoint {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main ?? NSScreen.screens.first
        guard let frame = screen?.visibleFrame else { return NSPoint(x: 100, y: 100) }
        let x = frame.midX - size.width / 2
        let y = frame.midY - size.height / 2
        return NSPoint(x: max(frame.minX + 8, min(x, frame.maxX - size.width - 8)),
                       y: max(frame.minY + 8, min(y, frame.maxY - size.height - 8)))
    }

    private func closeSwitcher() {
        if let m = keyMonitor {
            NSEvent.removeMonitor(m)
            keyMonitor = nil
        }
        panel?.orderOut(nil)
        panel = nil
        model = nil
    }

    private func installKeyMonitor() {
        if let m = keyMonitor { NSEvent.removeMonitor(m) }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { [weak self] event in
            guard let self, let model = self.model, let panel = self.panel, panel.isVisible else { return event }
            return self.handleKey(event, model: model) ? nil : event
        }
    }

    private func handleKey(_ event: NSEvent, model: SwitcherModel) -> Bool {
        // 日本語入力の変換中は Return / 矢印を IME に渡す
        if let textView = panel?.firstResponder as? NSTextView, textView.hasMarkedText() {
            return false
        }
        let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])
        let opt = flags.contains(.option)
        let ctrl = flags.contains(.control)
        let cmd = flags.contains(.command)
        let key = event.keyCode

        if key == 53 { // Esc
            closeSwitcher()
            return true
        }
        if key == 36 || key == 76 { // Return / Enter
            if let w = model.selectedWindow {
                closeSwitcher()
                WindowManager.raise(w)
            }
            return true
        }
        if key == 125 { // ↓
            if opt { applyLayout(.bottomHalf, to: model.selectedWindow, keepOpen: true) }
            else { model.moveSelection(by: 1) }
            return true
        }
        if key == 126 { // ↑
            if opt { applyLayout(.topHalf, to: model.selectedWindow, keepOpen: true) }
            else { model.moveSelection(by: -1) }
            return true
        }
        if key == 123 { // ←
            if opt { applyLayout(.leftHalf, to: model.selectedWindow, keepOpen: true); return true }
            return false
        }
        if key == 124 { // →
            if opt { applyLayout(.rightHalf, to: model.selectedWindow, keepOpen: true); return true }
            return false
        }
        if ctrl && opt {
            switch key {
            case 46: applyLayout(.maximize, to: model.selectedWindow, keepOpen: true); return true // M
            case 8: applyLayout(.center, to: model.selectedWindow, keepOpen: true); return true // C
            case 18: applyLayout(.left60, to: model.selectedWindow, keepOpen: true); return true // 1
            case 19: applyLayout(.right40, to: model.selectedWindow, keepOpen: true); return true // 2
            case 20: applyLayout(.left40, to: model.selectedWindow, keepOpen: true); return true // 3
            case 21: applyLayout(.right60, to: model.selectedWindow, keepOpen: true); return true // 4
            case 7: model.toggleSwapAnchor(); return true // X
            case 32: undoLast(keepOpen: true); return true // U
            case 3: if let w = model.selectedWindow { startFocus(on: w) }; return true // F
            default: break
            }
        }
        if cmd && key == 6 { // ⌘Z
            undoLast(keepOpen: true)
            return true
        }
        return false
    }

    // MARK: - Focus dimming

    private func startFocus(on window: ManagedWindow) {
        if let reason = window.blockingReason {
            model?.setStatus("「\(window.displayTitle)」: \(reason)", error: true)
            model?.focusToken += 1
            return
        }
        closeSwitcher()
        endFocus()
        WindowManager.raise(window)
        lastWindowIdentity = window.identity
        focusDimmer.show(around: window.frame, targetIdentity: window.identity)
        var lastFrame = window.frame
        focusTimer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] timer in
            MainActor.assumeIsolated {
                guard let self else { timer.invalidate(); return }
                guard NSWorkspace.shared.frontmostApplication?.processIdentifier == window.pid,
                      let frame = WindowManager.focusFrame(of: window),
                      NSScreen.screens.contains(where: { $0.frame.intersects(frame) }) else {
                    self.endFocus()
                    return
                }
                if frame != lastFrame {
                    lastFrame = frame
                    self.focusDimmer.show(around: frame, targetIdentity: window.identity)
                }
            }
        }
        if focusEscMonitor == nil {
            focusEscMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { [weak self] event in
                if event.keyCode == 53, let self, self.focusDimmer.isActive {
                    self.endFocus()
                    return nil
                }
                return event
            }
        }
    }

    private func endFocus() {
        focusTimer?.invalidate()
        focusTimer = nil
        focusDimmer.hide()
        if let m = focusEscMonitor {
            NSEvent.removeMonitor(m)
            focusEscMonitor = nil
        }
    }

    @objc private func focusLastWindowAction() {
        guard let identity = lastWindowIdentity, let w = WindowManager.findWindow(identity) else {
            showAlert("直前の窓が見つかりません", informative: "一覧から窓を選び、フォーカスボタンを押してください。")
            return
        }
        if let reason = w.blockingReason {
            showAlert("フォーカスできません", informative: "「\(w.displayTitle)」: \(reason)")
            return
        }
        startFocus(on: w)
    }

    @objc private func endFocusAction() { endFocus() }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        if menuItem.action == #selector(endFocusAction) { return focusDimmer.isActive }
        if menuItem.action == #selector(checkForUpdates) { return !updater.isBusy }
        return true
    }

    // MARK: - Window operations

    private func report(_ message: String, error: Bool, keepOpen: Bool) {
        if keepOpen {
            model?.setStatus(message, error: error)
            model?.focusToken += 1
        } else {
            showAlert(message)
        }
    }

    private func showAlert(_ message: String, informative: String? = nil) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = message
        if let informative { alert.informativeText = informative }
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }

    private func applyLayout(_ kind: LayoutKind, to window: ManagedWindow?, keepOpen: Bool) {
        if focusDimmer.isActive { endFocus() }
        guard let w = window else {
            report("窓が選択されていません", error: true, keepOpen: keepOpen)
            return
        }
        if let reason = w.blockingReason {
            report("「\(w.displayTitle)」: \(reason)", error: true, keepOpen: keepOpen)
            return
        }
        guard let display = WindowManager.display(containing: w.frame) else {
            report("画面情報を取得できません", error: true, keepOpen: keepOpen)
            return
        }
        let target = LayoutCalculator.frame(for: kind, visibleFrame: display.visibleFrame, currentFrame: w.frame)
        do {
            try WindowManager.setFrame(target, for: w)
            undoHistory.push(UndoRecord(title: kind.title, changes: [FrameChange(identity: w.identity, frame: w.frame)]))
            lastWindowIdentity = w.identity
            if keepOpen {
                model?.reload(select: w.identity)
                report("「\(w.displayTitle)」を\(kind.title)に配置しました", error: false, keepOpen: true)
            } else {
                model?.reload(select: w.identity)
            }
        } catch {
            report("「\(w.displayTitle)」: \(error.localizedDescription)", error: true, keepOpen: keepOpen)
        }
    }

    private func moveToAdjacentDisplay(_ window: ManagedWindow?, direction: Int, keepOpen: Bool) {
        guard let w = window else {
            report("窓が選択されていません", error: true, keepOpen: keepOpen)
            return
        }
        if let reason = w.blockingReason {
            report("「\(w.displayTitle)」: \(reason)", error: true, keepOpen: keepOpen)
            return
        }
        let displays = WindowManager.displays()
        let current = WindowManager.display(containing: w.frame, in: displays)
        guard let result = LayoutCalculator.adjacentDisplayFrame(currentFrame: w.frame, currentDisplayID: current?.id, displays: displays, direction: direction) else {
            report("移動先の画面がありません（画面が1枚のみです）", error: true, keepOpen: keepOpen)
            return
        }
        do {
            try WindowManager.setFrame(result.frame, for: w)
            undoHistory.push(UndoRecord(title: "隣の画面へ移動", changes: [FrameChange(identity: w.identity, frame: w.frame)]))
            lastWindowIdentity = w.identity
            model?.reload(select: w.identity)
            report("「\(w.displayTitle)」を\(direction > 0 ? "隣" : "前")の画面へ移動しました", error: false, keepOpen: keepOpen)
        } catch {
            report("「\(w.displayTitle)」: \(error.localizedDescription)", error: true, keepOpen: keepOpen)
        }
    }

    private func swapWindows(_ a: WindowIdentity, _ b: WindowIdentity, keepOpen: Bool) {
        if a == b {
            report("同じ窓は入れ替えられません", error: true, keepOpen: keepOpen)
            return
        }
        let list = WindowManager.enumerateWindows()
        guard let wa = list.first(where: { $0.identity == a }), let wb = list.first(where: { $0.identity == b }) else {
            report("入れ替え対象の窓が見つかりません（閉じられた可能性があります）", error: true, keepOpen: keepOpen)
            return
        }
        if let reason = wa.blockingReason {
            report("「\(wa.displayTitle)」: \(reason)", error: true, keepOpen: keepOpen)
            return
        }
        if let reason = wb.blockingReason {
            report("「\(wb.displayTitle)」: \(reason)", error: true, keepOpen: keepOpen)
            return
        }
        let fa = wa.frame
        let fb = wb.frame
        do {
            try WindowManager.setFrame(fb, for: wa)
            do {
                try WindowManager.setFrame(fa, for: wb)
            } catch {
                // B が失敗したら A を元に戻す
                try? WindowManager.setFrame(fa, for: wa)
                throw error
            }
            undoHistory.push(UndoRecord(title: "入れ替え", changes: [
                FrameChange(identity: wa.identity, frame: fa),
                FrameChange(identity: wb.identity, frame: fb),
            ]))
            lastWindowIdentity = wa.identity
            model?.reload(select: wa.identity)
            report("「\(wa.displayTitle)」と「\(wb.displayTitle)」を入れ替えました", error: false, keepOpen: keepOpen)
        } catch {
            report("入れ替えに失敗しました: \(error.localizedDescription)", error: true, keepOpen: keepOpen)
        }
    }

    @objc private func applyLayoutToLast(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let kind = LayoutKind(rawValue: raw) else { return }
        guard let identity = lastWindowIdentity else {
            showAlert("まだ窓を操作していません", informative: "「ウィンドウを選ぶ…」から窓を選んでください。")
            return
        }
        guard let w = WindowManager.findWindow(identity) else {
            showAlert("直前の窓が見つかりません", informative: "窓が閉じられた可能性があります。")
            return
        }
        applyLayout(kind, to: w, keepOpen: false)
    }

    @objc private func moveLastToPreviousDisplay() { moveLast(direction: -1) }
    @objc private func moveLastToNextDisplay() { moveLast(direction: 1) }

    private func moveLast(direction: Int) {
        guard let identity = lastWindowIdentity, let w = WindowManager.findWindow(identity) else {
            showAlert("直前の窓が見つかりません", informative: "窓が閉じられた可能性があります。")
            return
        }
        moveToAdjacentDisplay(w, direction: direction, keepOpen: false)
    }

    @objc private func undoAction() { undoLast(keepOpen: false) }

    private func undoLast(keepOpen: Bool) {
        guard let record = undoHistory.pop() else {
            report("取り消せる操作はありません", error: true, keepOpen: keepOpen)
            return
        }
        let current = WindowManager.enumerateWindows()
        var restored = 0
        var skipped: [String] = []
        for change in record.changes {
            guard let w = current.first(where: { $0.identity == change.identity }) else {
                skipped.append("「\(change.identity.title.isEmpty ? "タイトルなし" : change.identity.title)」は閉じられています")
                continue
            }
            if let reason = w.blockingReason {
                skipped.append("「\(w.displayTitle)」: \(reason)")
                continue
            }
            do {
                let visible = WindowManager.display(containing: change.frame)?.visibleFrame
                let frame = visible.map { CoordinateConverter.clamp(change.frame, into: $0) } ?? change.frame
                try WindowManager.setFrame(frame, for: w)
                restored += 1
            } catch {
                skipped.append("「\(w.displayTitle)」: \(error.localizedDescription)")
            }
        }
        if restored == 0 {
            undoHistory.push(record)
            report("元に戻せませんでした: \(skipped.joined(separator: " / "))", error: true, keepOpen: keepOpen)
            return
        }
        if let first = record.changes.first { lastWindowIdentity = first.identity }
        let message = skipped.isEmpty ? "「\(record.title)」を取り消しました" : "一部を元に戻しました（スキップ: \(skipped.joined(separator: " / "))）"
        if keepOpen {
            model?.reload()
            report(message, error: !skipped.isEmpty, keepOpen: true)
        } else if !skipped.isEmpty {
            showAlert("一部の窓を元に戻せませんでした", informative: skipped.joined(separator: "\n"))
        }
    }

    // MARK: - Layouts

    private func currentDisplays() -> [DisplayInfo] { WindowManager.displays() }
    private func currentSignature() -> String { displaySignature(currentDisplays()) }

    @objc private func saveLayoutAction() {
        guard WindowManager.isAccessibilityTrusted else {
            showAlert("アクセシビリティが許可されていません", informative: "「権限と使い方…」から許可してください。")
            return
        }
        let windows = WindowManager.enumerateWindows().filter { $0.isMovable }
        let displays = currentDisplays()
        guard !windows.isEmpty, !displays.isEmpty else {
            showAlert("保存できる窓がありません", informative: "操作可能な通常ウィンドウを開いてから保存してください。")
            return
        }
        guard let name = promptLayoutName(count: displays.count) else { return }
        var saved: [SavedWindow] = []
        for w in windows {
            guard let d = WindowManager.display(containing: w.frame, in: displays) else { continue }
            saved.append(SavedWindow(
                bundleID: w.bundleID,
                appName: w.appName,
                title: w.title,
                ordinal: w.identity.ordinal,
                displayID: d.id,
                displayName: d.name,
                normalizedFrame: SavedWindow.normalized(frame: w.frame, in: d),
                frame: w.frame
            ))
        }
        let layout = SavedLayout(name: name, displaySignature: displaySignature(displays), windows: saved)
        layoutStore.save(layout)
        lastLayouts[layout.displaySignature] = name
        showAlert("レイアウト「\(name)」を保存しました", informative: "\(saved.count) 個の窓を、現在の \(displays.count) 画面構成用として保存しました。")
    }

    private func promptLayoutName(count: Int) -> String? {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "現在の配置に名前を付けます"
        alert.informativeText = "保存したレイアウトは、この画面構成（\(count) 画面）ごとに管理されます。同じ名前は上書きされます。"
        alert.addButton(withTitle: "保存")
        alert.addButton(withTitle: "キャンセル")
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 280, height: 24))
        field.placeholderString = "例: 作業用"
        alert.accessoryView = field
        alert.window.initialFirstResponder = field
        let response = alert.runModal()
        guard response == .alertFirstButtonReturn else { return nil }
        let name = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.isEmpty {
            showAlert("名前が入力されていません")
            return nil
        }
        return name
    }

    @objc private func restoreLayoutFromMenu(_ sender: NSMenuItem) {
        guard let name = sender.representedObject as? String else { return }
        restoreLayout(named: name, auto: false)
    }

    @objc private func deleteLayoutFromMenu(_ sender: NSMenuItem) {
        guard let name = sender.representedObject as? String else { return }
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "レイアウト「\(name)」を削除しますか？"
        alert.informativeText = "この操作は取り消せません。"
        alert.addButton(withTitle: "削除")
        alert.addButton(withTitle: "キャンセル")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let sig = currentSignature()
        layoutStore.delete(name: name, signature: sig)
        if lastLayouts[sig] == name { lastLayouts.removeValue(forKey: sig) }
    }

    private func restoreLayout(named name: String, auto: Bool) {
        guard WindowManager.isAccessibilityTrusted else {
            if !auto { showAlert("アクセシビリティが許可されていません", informative: "「権限と使い方…」から許可してください。") }
            return
        }
        let displays = currentDisplays()
        let sig = displaySignature(displays)
        guard let layout = layoutStore.layout(named: name, signature: sig) else {
            if !auto { showAlert("レイアウト「\(name)」が見つかりません", informative: "画面構成が変わった場合、その構成用のレイアウトは別に管理されます。") }
            return
        }
        let windows = WindowManager.enumerateWindows()
        let candidates = windows.map {
            WindowCandidate(bundleID: $0.bundleID, appName: $0.appName, title: $0.title, ordinal: $0.identity.ordinal)
        }
        let matches = WindowMatcher.match(saved: layout.windows, candidates: candidates)
        let targets = RestorePlanner.plan(windows: layout.windows, displays: displays)
        var changes: [FrameChange] = []
        var restored = 0
        var skipped: [String] = []

        for match in matches {
            let target = targets[match.savedIndex]
            let w = windows[match.candidateIndex]
            if let reason = w.blockingReason {
                skipped.append("「\(w.displayTitle)」: \(reason)")
                continue
            }
            do {
                try WindowManager.setFrame(target.frame, for: w)
                changes.append(FrameChange(identity: w.identity, frame: w.frame))
                restored += 1
            } catch {
                skipped.append("「\(w.displayTitle)」: \(error.localizedDescription)")
            }
        }
        let unmatched = layout.windows.count - matches.count
        if unmatched > 0 { skipped.append("見つからない窓 \(unmatched) 個") }
        if !changes.isEmpty {
            undoHistory.push(UndoRecord(title: "レイアウト「\(name)」の復元", changes: changes))
            if let first = changes.first { lastWindowIdentity = first.identity }
        }
        lastLayouts[layout.displaySignature] = name
        model?.reload()

        if auto {
            statusItem.button?.toolTip = "Mado — レイアウト「\(name)」を自動復元（\(restored) 窓\(skipped.isEmpty ? "" : "、スキップ \(skipped.count)")）"
        } else {
            var lines = ["\(restored) 個の窓を復元しました。"]
            if !skipped.isEmpty { lines.append("スキップ:\n" + skipped.joined(separator: "\n")) }
            showAlert("レイアウト「\(name)」を復元しました", informative: lines.joined(separator: "\n\n"))
        }
    }

    // MARK: - Screen changes

    @objc private func screensChanged() {
        if focusDimmer.isActive { endFocus() }
        pendingScreenRestore?.cancel()
        guard autoRestore else { return }
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.autoRestore, let name = self.lastLayouts[self.currentSignature()] else { return }
            self.restoreLayout(named: name, auto: true)
        }
        pendingScreenRestore = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2, execute: work)
    }

    @objc private func quit() {
        endFocus()
        NSApp.terminate(nil)
    }
}

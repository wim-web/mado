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
    private var reference = ReferenceShortcuts.local()
    private var cycleKey: Shortcut?
    private let cycle = WindowCycleController()
    private var lastPlacement: (id: String, window: ManagedWindow.Handle, frame: CGRect)?
    private var delegatedKeys: [HotKeyAction: String] = [:]
    private let layoutStore = LayoutStore()
    private var undoHistory = UndoHistory()
    private var lastWindowIdentity: WindowIdentity?
    private var autoRestore = false
    private var lastLayouts: [String: String] = [:] {
        didSet { defaults.set(lastLayouts, forKey: "lastLayouts") }
    }
    private var pendingScreenRestore: DispatchWorkItem?
    private var placements = PlacementSettings()
    private var failedKeys = Set<HotKeyAction>()
    private var unavailable: Set<String> {
        Set(failedKeys.compactMap { if case .placement(let id) = $0 { return id }; return nil })
    }
    private let focusDimmer = FocusDimmer()
    private var focusEscMonitor: Any?
    private var focusTimer: Timer?
    private var pendingRaise: Task<Void, Never>?

    private let defaults = UserDefaults.standard

    func applicationDidFinishLaunching(_ notification: Notification) {
        loadPreferences()
        setupMenus()
        setupStatusItem()
        registerCurrentKeys()
        let center = NSWorkspace.shared.notificationCenter
        for event in [NSWorkspace.willLaunchApplicationNotification, NSWorkspace.didLaunchApplicationNotification,
                      NSWorkspace.didTerminateApplicationNotification, NSWorkspace.didDeactivateApplicationNotification] {
            center.addObserver(self, selector: #selector(referenceAppChanged(_:)), name: event, object: nil)
        }
        NotificationCenter.default.addObserver(self, selector: #selector(screensChanged), name: NSApplication.didChangeScreenParametersNotification, object: nil)
        updateSubscription = updater.$hasUpdate.removeDuplicates().sink { [weak self] available in
            self?.updateStatusButton(hasUpdate: available)
        }
        updater.start()
        if !CommandLine.arguments.contains("--background") {
            DispatchQueue.main.async { [weak self] in self?.showMainWindow() }
        }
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

    func applicationDidResignActive(_ notification: Notification) {
        cycle.cancel()
        if panel != nil { closeSwitcher() }
    }

    func applicationWillTerminate(_ notification: Notification) {
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        cycle.cancel()
        hotKeys.unregister()
        AccessibilityPermissionGuide.shared.dismiss()
        updateSubscription?.cancel()
        updater.shutdown()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    // MARK: - Preferences

    private func loadPreferences() {
        let decoder = JSONDecoder()
        let saved = defaults.data(forKey: "controls").flatMap { try? decoder.decode(ControlProfile.self, from: $0) }
        let legacy = defaults.data(forKey: "shortcut").flatMap { try? decoder.decode(Shortcut.self, from: $0) }
        let profile = ControlProfile.starting(from: saved, legacy: legacy, reference: reference)
        shortcut = profile.launcher
        cycleKey = profile.cycle
        placements = profile.placements
        if saved != profile, profile.error == nil, let data = try? JSONEncoder().encode(profile) {
            defaults.set(data, forKey: "controls")
        }
        autoRestore = defaults.bool(forKey: "autoRestore")
        lastLayouts = defaults.dictionary(forKey: "lastLayouts") as? [String: String] ?? [:]
    }

    // MARK: - Menus

    private func setupStatusItem() {
        if statusItem == nil {
            statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
            statusItem.button?.image = MadoIcon.statusImage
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
        button.toolTip = "Mado — 検索・配置パネルを開く（\(shortcut.readableDisplay)）\(availability)"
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
        appMenu.addItem(menuItem("権限…", #selector(showOnboarding)))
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
        menu.addItem(menuItem("検索・配置パネルを開く…  (\(shortcut.readableDisplay))", #selector(openSwitcherAction)))
        menu.addItem(.separator())
        let windowItem = NSMenuItem(title: "ウィンドウ", action: nil, keyEquivalent: "")
        windowItem.submenu = buildWindowMenu(includeOpen: false)
        menu.addItem(windowItem)
        let layoutItem = NSMenuItem(title: "レイアウト", action: nil, keyEquivalent: "")
        layoutItem.submenu = buildLayoutMenu()
        menu.addItem(layoutItem)
        menu.addItem(.separator())
        menu.addItem(menuItem("権限…", #selector(showOnboarding)))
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
            menu.addItem(menuItem("検索・配置パネルを開く…  (\(shortcut.readableDisplay))", #selector(openSwitcherAction)))
        }
        menu.addItem(menuItem("2つの窓を入れ替える…", #selector(openSwitcherForSwap)))
        menu.addItem(.separator())
        let lastItem = NSMenuItem(title: "直前の窓", action: nil, keyEquivalent: "")
        let lastMenu = NSMenu(title: "直前の窓")
        for kind in placements.placements {
            let hint = placements.shortcut(for: kind).map { "  (\($0.readableDisplay))" } ?? ""
            let item = menuItem(kind.title + hint, #selector(applyLayoutToLast(_:)))
            item.representedObject = kind.id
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

    private var controls: ControlProfile {
        ControlProfile(launcher: shortcut, cycle: cycleKey, placements: placements)
    }

    private func bindings(_ profile: ControlProfile) -> [HotKeyAction: Shortcut] {
        var result: [HotKeyAction: Shortcut] = [.launcher: profile.launcher]
        if let cycle = profile.cycle {
            result[.cycle(reverse: false)] = cycle
            result[.cycle(reverse: true)] = cycle.reversedCycle
        }
        for placement in profile.placements.placements {
            result[.placement(placement.id)] = profile.placements.shortcut(for: placement)
        }
        return result
    }

    @objc private func referenceAppChanged(_ notification: Notification) {
        guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
              let id = app.bundleIdentifier, id == "com.lwouis.alt-tab-macos" || id == "com.knollsoft.Rectangle" else { return }
        guard prefsModel?.recording == nil else { return }
        if notification.name == NSWorkspace.willLaunchApplicationNotification {
            failedKeys = register(bindings(controls), launching: id)
            updateConflicts()
        } else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
                guard let self, self.prefsModel?.recording == nil else { return }
                self.registerCurrentKeys()
            }
        }
    }

    private func register(_ keys: [HotKeyAction: Shortcut], launching: String? = nil) -> Set<HotKeyAction> {
        reference = ReferenceShortcuts.local()
        prefsModel?.reference = reference
        func isRunning(_ id: String) -> Bool {
            launching == id || NSRunningApplication.runningApplications(withBundleIdentifier: id).contains { !$0.isTerminated }
        }
        let altTabRunning = isRunning("com.lwouis.alt-tab-macos")
        let rectangleRunning = isRunning("com.knollsoft.Rectangle")
        delegatedKeys = keys.compactMapValues {
            reference.owner(of: $0, altTabRunning: altTabRunning, rectangleRunning: rectangleRunning)
        }
        let failures = hotKeys.update(keys.filter { delegatedKeys[$0.key] == nil }) { [weak self] action in
            MainActor.assumeIsolated { self?.handleHotKey(action) }
        }
        return Set(failures.keys)
    }

    private func registerCurrentKeys() {
        failedKeys = register(bindings(controls))
        updateConflicts()
    }

    private func updateConflicts() {
        prefsModel?.unavailable = unavailable
        prefsModel?.launcherUnavailable = failedKeys.contains(.launcher)
        prefsModel?.cycleUnavailable = failedKeys.contains(.cycle(reverse: false)) || failedKeys.contains(.cycle(reverse: true))
        prefsModel?.delegated = delegatedKeys
        model?.unavailable = unavailable
    }

    private func applyControls(_ profile: ControlProfile) -> String? {
        if let error = profile.error { return error }
        guard let data = try? JSONEncoder().encode(profile) else { return "キーと配置を保存できませんでした。" }
        let old = bindings(controls)
        let requested = bindings(profile)
        let failures = register(requested)
        if let action = failures.first(where: { old[$0] != requested[$0] }), let key = requested[action] {
            if prefsModel?.recording != nil { hotKeys.unregister() }
            else { registerCurrentKeys() }
            return "\(key.readableDisplay) を登録できません。別のキーを指定してください。"
        }
        failedKeys = failures
        shortcut = profile.launcher
        placements = profile.placements
        cycleKey = profile.cycle
        lastPlacement = nil
        defaults.set(data, forKey: "controls")
        updateConflicts()
        model?.placements = placements
        setupMenus()
        setupStatusItem()
        return nil
    }

    private func handleHotKey(_ action: HotKeyAction) {
        guard prefsModel?.recording == nil, NSApp.modalWindow == nil else { return }
        switch action {
        case .cycle(let reverse):
            guard let cycleKey else { return }
            guard WindowManager.isAccessibilityTrusted else { showOnboarding(); return }
            if !cycle.isActive {
                pendingRaise?.cancel()
                closeSwitcher()
                endFocus()
            }
            cycle.step(reverse: reverse, shortcut: cycleKey) { [weak self] window in
                self?.raiseWindow(window)
            }
        case .launcher:
            cycle.cancel()
            if focusDimmer.isActive { endFocus() }
            else if panel?.isKeyWindow == true { model?.moveSelection(by: 1) }
            else { openSwitcher(selectPrevious: true) }
        case .placement(let id):
            guard let kind = placements.placements.first(where: { $0.id == id }) else { return }
            if panel?.isKeyWindow == true {
                applyLayout(kind, to: model?.selectedWindow, keepOpen: true)
            } else if !WindowManager.isAccessibilityTrusted {
                showOnboarding()
            } else if let window = WindowManager.focusedWindow() {
                applyLayout(kind, to: window, keepOpen: false)
            } else {
                NSSound.beep()
            }
        }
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
            let win = MadoWindow(contentRect: NSRect(origin: .zero, size: OnboardingView.contentSize),
                                 styleMask: [.titled, .closable, .miniaturizable, .resizable],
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
        cycle.cancel()
        closeSwitcher()
        if prefsModel?.recording == nil { registerCurrentKeys() }
        if prefsWindow == nil {
            let pm = PrefsModel(shortcut: shortcut, autoRestore: autoRestore)
            pm.placements = placements
            pm.unavailable = unavailable
            pm.launcherUnavailable = failedKeys.contains(.launcher)
            pm.cycleKey = cycleKey
            pm.reference = reference
            pm.onApply = { [weak self] in self?.applyControls($0) }
            pm.onRecordingChange = { [weak self] recording in
                if recording { self?.hotKeys.unregister() }
                else { self?.registerCurrentKeys() }
            }
            pm.onAutoRestoreChange = { [weak self] value in
                guard let self else { return }
                self.autoRestore = value
                self.defaults.set(value, forKey: "autoRestore")
            }
            prefsModel = pm
            updateConflicts()
            let win = MadoWindow(contentRect: NSRect(origin: .zero, size: PreferencesView.contentSize),
                                 styleMask: [.titled, .closable, .miniaturizable, .resizable],
                                 backing: .buffered, defer: false)
            win.title = "Mado の設定"
            win.isReleasedWhenClosed = false
            win.delegate = self
            win.contentViewController = NSHostingController(rootView: PreferencesView(model: pm))
            win.setContentSize(PreferencesView.contentSize)
            win.center()
            prefsWindow = win
        }
        NSApp.activate(ignoringOtherApps: true)
        if prefsWindow?.isMiniaturized == true { prefsWindow?.deminiaturize(nil) }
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

    @objc private func openSwitcherAction() {
        if focusDimmer.isActive { endFocus() }
        openSwitcher()
    }
    @objc private func openSwitcherForSwap() { openSwitcher(hint: "入れ替える2つの窓を選び、⌃⌥X を押すか「入れ替え元にする」→ もう一方で「入れ替える」を押してください。", swapMode: true) }

    private func openSwitcher(hint: String = "", swapMode: Bool = false, selectPrevious: Bool = false) {
        cycle.cancel()
        pendingRaise?.cancel()
        if focusDimmer.isActive { endFocus() }
        if let panel, panel.isVisible {
            if swapMode { model?.hint = hint }
            model?.reload()
            NSApp.activate(ignoringOtherApps: true)
            panel.makeKeyAndOrderFront(nil)
            return
        }
        let focused = WindowManager.focusedWindow()
        let m = SwitcherModel()
        m.placements = placements
        m.unavailable = unavailable
        m.onPreferences = { [weak self] in self?.showPreferences() }
        m.hint = hint
        m.onClose = { [weak self] in self?.closeSwitcher() }
        m.onOpenSettings = { [weak self] in
            self?.closeSwitcher()
            AccessibilityPermissionGuide.shared.openSettings()
        }
        m.onRefresh = { [weak self] in
            self?.model?.reload()
            self?.model?.setStatus("権限を再確認しました")
        }
        m.onRaise = { [weak self] window in
            self?.raiseWindow(window)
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
        m.reload(select: focused?.identity)
        if selectPrevious, let index = WindowManager.initialSwitchIndex(in: m.windows, focused: focused) {
            m.selectedIndex = index
        } else if focused == nil, let first = m.windows.first(where: { !$0.isMinimized }) {
            m.select(first)
        }
        if failedKeys.contains(.launcher) {
            m.setStatus("検索・配置パネルのショートカットが競合しています。設定で変更してください。", error: true)
        }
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
            guard let self, let model = self.model, let panel = self.panel, panel.isKeyWindow, event.window === panel else { return event }
            return self.handleKey(event, model: model) ? nil : event
        }
    }

    private func handleKey(_ event: NSEvent, model: SwitcherModel) -> Bool {
        // 日本語入力の変換中は Return / 矢印を IME に渡す
        if let textView = panel?.firstResponder as? NSTextView, textView.hasMarkedText() {
            return false
        }
        let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])
        let key = event.keyCode
        let binding = HotKeyManager.shortcut(for: event)
        if let kind = placements.match(keyCode: binding.keyCode, modifiers: binding.modifiers) {
            applyLayout(kind, to: model.selectedWindow, keepOpen: true)
            return true
        }
        if flags == .option, (123...126).contains(key),
           let kind = placements.placements.first(where: { $0.defaultShortcut?.keyCode == binding.keyCode }),
           let current = placements.shortcut(for: kind),
           current == kind.defaultShortcut || current == reference.rectangle[kind.id] {
            applyLayout(kind, to: model.selectedWindow, keepOpen: true)
            return true
        }
        switch (flags, key) {
        case ([], 53): closeSwitcher()
        case ([], 36), ([], 76): model.activateSelectedWindow()
        case ([], 125), ([], 48): model.moveSelection(by: 1)
        case ([], 126), (.shift, 48): model.moveSelection(by: -1)
        case (.command, 43): showPreferences()
        case ([.control, .option], 7): model.toggleSwapAnchor()
        case ([.control, .option], 32), (.command, 6): undoLast(keepOpen: true)
        case ([.control, .option], 3):
            if let window = model.selectedWindow { startFocus(on: window) }
        default: return false
        }
        return true
    }

    private func raiseWindow(_ window: ManagedWindow, thenFocus: Bool = false) {
        closeSwitcher()
        endFocus()
        pendingRaise?.cancel()
        pendingRaise = Task { [weak self] in
            guard let self, !Task.isCancelled else { return }
            do {
                try await WindowManager.raise(window)
                guard !Task.isCancelled else { return }
                lastWindowIdentity = window.identity
                if thenFocus { dimOtherWindows(around: window) }
            } catch {
                guard !Task.isCancelled else { return }
                pendingRaise = nil
                openSwitcher()
                model?.setStatus(error.localizedDescription, error: true)
            }
        }
    }

    // MARK: - Focus dimming

    private func startFocus(on window: ManagedWindow) {
        if let reason = window.blockingReason {
            model?.setStatus("「\(window.displayTitle)」: \(reason)", error: true)
            model?.focusToken += 1
            return
        }
        raiseWindow(window, thenFocus: true)
    }

    private func dimOtherWindows(around window: ManagedWindow) {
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

    private func applyLayout(_ kind: Placement, to window: ManagedWindow?, keepOpen: Bool) {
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
        let repeated = reference.repeatResize && lastPlacement.map {
            $0.id == kind.id && $0.window == w.handle &&
            abs($0.frame.minX - w.frame.minX) <= 2 && abs($0.frame.minY - w.frame.minY) <= 2 &&
            abs($0.frame.width - w.frame.width) <= 2 && abs($0.frame.height - w.frame.height) <= 2
        } == true
        let target = kind.frame(visibleFrame: display.visibleFrame, currentFrame: w.frame, repeated: repeated)
        if target == w.frame {
            lastPlacement = (kind.id, w.handle, w.frame)
            return
        }
        do {
            try WindowManager.setFrame(target, for: w)
            lastPlacement = (kind.id, w.handle, WindowManager.focusFrame(of: w) ?? target)
            undoHistory.push(UndoRecord(title: kind.title, changes: [FrameChange(identity: w.identity, frame: w.frame)]))
            lastWindowIdentity = w.identity
            model?.reload(select: w.identity)
            if keepOpen {
                report("「\(w.displayTitle)」を\(kind.title)に配置しました", error: false, keepOpen: true)
            }
        } catch {
            report("「\(w.displayTitle)」: \(error.localizedDescription)", error: true, keepOpen: keepOpen)
        }
    }

    private func moveToAdjacentDisplay(_ window: ManagedWindow?, direction: Int, keepOpen: Bool) {
        lastPlacement = nil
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
        lastPlacement = nil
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
        guard let raw = sender.representedObject as? String, let kind = placements.placements.first(where: { $0.id == raw }) else { return }
        guard let identity = lastWindowIdentity else {
            showAlert("まだ窓を操作していません", informative: "検索・配置パネルから窓を選んでください。")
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
        lastPlacement = nil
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
            showAlert("アクセシビリティが許可されていません", informative: "「権限…」から許可してください。")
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
            if !auto { showAlert("アクセシビリティが許可されていません", informative: "「権限…」から許可してください。") }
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

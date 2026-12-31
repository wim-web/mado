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
    private var onboardingWindow: NSWindow?
    private var prefsWindow: NSWindow?
    private var prefsModel: PrefsModel?
    private let hotKeys = HotKeyManager()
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
        if let window = NSApp.modalWindow ?? prefsWindow ?? onboardingWindow {
            NSApp.activate(ignoringOtherApps: true)
            if window.isMiniaturized { window.deminiaturize(nil) }
            window.makeKeyAndOrderFront(nil)
        } else if !defaults.bool(forKey: "hasSeenOnboarding") || !WindowManager.isAccessibilityTrusted {
            defaults.set(true, forKey: "hasSeenOnboarding")
            showOnboarding()
        } else {
            showPreferences()
        }
    }

    func applicationDidResignActive(_ notification: Notification) {
        cycle.cancel()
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
        let profile = ControlProfile.starting(from: saved, reference: reference)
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
        let cycleHint = cycleKey.map { " — 窓を切り替える（\($0.readableDisplay)）" } ?? ""
        button.toolTip = "Mado\(cycleHint)\(availability)"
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
        menu.addItem(menuItem("設定…", #selector(showPreferences), key: ","))
        menu.addItem(menuItem("権限…", #selector(showOnboarding)))
        menu.addItem(.separator())
        let windowItem = NSMenuItem(title: "ウィンドウ", action: nil, keyEquivalent: "")
        windowItem.submenu = buildWindowMenu()
        menu.addItem(windowItem)
        let layoutItem = NSMenuItem(title: "レイアウト", action: nil, keyEquivalent: "")
        layoutItem.submenu = buildLayoutMenu()
        menu.addItem(layoutItem)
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

    private func buildWindowMenu() -> NSMenu {
        let menu = NSMenu(title: "ウィンドウ")
        menu.addItem(menuItem("2つの窓を入れ替える…", #selector(chooseWindowsToSwap)))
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
        ControlProfile(cycle: cycleKey, placements: placements)
    }

    @objc private func referenceAppChanged(_ notification: Notification) {
        guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
              let id = app.bundleIdentifier, id == "com.lwouis.alt-tab-macos" || id == "com.knollsoft.Rectangle" else { return }
        guard prefsModel?.recording == nil else { return }
        if notification.name == NSWorkspace.willLaunchApplicationNotification {
            failedKeys = register(controls.bindings, launching: id)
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
        failedKeys = register(controls.bindings)
        updateConflicts()
    }

    private func updateConflicts() {
        prefsModel?.unavailable = unavailable
        prefsModel?.cycleUnavailable = failedKeys.contains(.cycle(reverse: false)) || failedKeys.contains(.cycle(reverse: true))
        prefsModel?.delegated = delegatedKeys
    }

    private func applyControls(_ profile: ControlProfile) -> String? {
        if let error = profile.error { return error }
        guard let data = try? JSONEncoder().encode(profile) else { return "キーと配置を保存できませんでした。" }
        let old = controls.bindings
        let requested = profile.bindings
        let failures = register(requested)
        if let action = failures.first(where: { old[$0] != requested[$0] }), let key = requested[action] {
            if prefsModel?.recording != nil { hotKeys.unregister() }
            else { registerCurrentKeys() }
            return "\(key.readableDisplay) を登録できません。別のキーを指定してください。"
        }
        failedKeys = failures
        placements = profile.placements
        cycleKey = profile.cycle
        lastPlacement = nil
        defaults.set(data, forKey: "controls")
        updateConflicts()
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
                endFocus()
            }
            cycle.step(reverse: reverse, shortcut: cycleKey) { [weak self] window in
                self?.raiseWindow(window)
            }
        case .placement(let id):
            guard let kind = placements.placements.first(where: { $0.id == id }) else { return }
            if !WindowManager.isAccessibilityTrusted {
                showOnboarding()
            } else if let window = WindowManager.focusedWindow() {
                applyLayout(kind, to: window)
            } else {
                NSSound.beep()
            }
        }
    }

    // MARK: - Onboarding / Preferences

    @objc private func checkForUpdates() {
        guard !updater.isBusy else { return }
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
        if prefsModel?.recording == nil { registerCurrentKeys() }
        if prefsWindow == nil {
            let pm = PrefsModel(autoRestore: autoRestore)
            pm.placements = placements
            pm.unavailable = unavailable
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

    private func raiseWindow(_ window: ManagedWindow, thenFocus: Bool = false) {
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
                NSSound.beep()
            }
        }
    }

    // MARK: - Focus dimming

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
            showAlert("直前の窓が見つかりません", informative: "窓を切り替えるか、配置してから実行してください。")
            return
        }
        if let reason = w.blockingReason {
            showAlert("フォーカスできません", informative: "「\(w.displayTitle)」: \(reason)")
            return
        }
        raiseWindow(w, thenFocus: true)
    }

    @objc private func endFocusAction() { endFocus() }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        if menuItem.action == #selector(endFocusAction) { return focusDimmer.isActive }
        if menuItem.action == #selector(checkForUpdates) { return !updater.isBusy }
        return true
    }

    // MARK: - Window operations

    private func showAlert(_ message: String, informative: String? = nil) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = message
        if let informative { alert.informativeText = informative }
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }

    private func applyLayout(_ kind: Placement, to w: ManagedWindow) {
        if focusDimmer.isActive { endFocus() }
        if let reason = w.blockingReason {
            showAlert("「\(w.displayTitle)」: \(reason)")
            return
        }
        guard let display = WindowManager.display(containing: w.frame) else {
            showAlert("画面情報を取得できません")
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
        } catch {
            showAlert("「\(w.displayTitle)」: \(error.localizedDescription)")
        }
    }

    private func moveToAdjacentDisplay(_ w: ManagedWindow, direction: Int) {
        lastPlacement = nil
        if let reason = w.blockingReason {
            showAlert("「\(w.displayTitle)」: \(reason)")
            return
        }
        let displays = WindowManager.displays()
        let current = WindowManager.display(containing: w.frame, in: displays)
        guard let result = LayoutCalculator.adjacentDisplayFrame(currentFrame: w.frame, currentDisplayID: current?.id, displays: displays, direction: direction) else {
            showAlert("移動先の画面がありません（画面が1枚のみです）")
            return
        }
        do {
            try WindowManager.setFrame(result.frame, for: w)
            undoHistory.push(UndoRecord(title: "隣の画面へ移動", changes: [FrameChange(identity: w.identity, frame: w.frame)]))
            lastWindowIdentity = w.identity
        } catch {
            showAlert("「\(w.displayTitle)」: \(error.localizedDescription)")
        }
    }

    @objc private func chooseWindowsToSwap() {
        guard WindowManager.isAccessibilityTrusted else { showOnboarding(); return }
        let focused = WindowManager.focusedWindow()
        let windows = WindowManager.enumerateWindows().filter(\.isMovable)
        guard windows.count >= 2 else {
            showAlert("入れ替えには操作できる窓が2つ必要です")
            return
        }
        let first = windows.firstIndex { $0.handle == focused?.handle } ?? 0
        let next = WindowManager.initialSwitchIndex(in: windows, focused: windows[first])
        let second = next.flatMap { $0 == first ? nil : $0 } ?? (first == 0 ? 1 : 0)
        let choices = [first, second].map { index in
            let popup = NSPopUpButton(frame: .zero, pullsDown: false)
            for (offset, window) in windows.enumerated() {
                popup.addItem(withTitle: "\(offset + 1). \(window.appName) — \(window.displayTitle)")
            }
            popup.selectItem(at: index)
            popup.widthAnchor.constraint(equalToConstant: 340).isActive = true
            return popup
        }
        let stack = NSStackView(views: choices)
        stack.orientation = .vertical
        stack.frame.size = stack.fittingSize
        let alert = NSAlert()
        alert.messageText = "位置とサイズを入れ替える窓を選択"
        alert.accessoryView = stack
        alert.addButton(withTitle: "入れ替える")
        alert.addButton(withTitle: "キャンセル")
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let a = choices[0].indexOfSelectedItem
        let b = choices[1].indexOfSelectedItem
        guard windows.indices.contains(a), windows.indices.contains(b) else { return }
        swapWindows(windows[a].handle, windows[b].handle)
    }

    private func swapWindows(_ a: ManagedWindow.Handle, _ b: ManagedWindow.Handle) {
        lastPlacement = nil
        if a == b {
            showAlert("同じ窓は入れ替えられません")
            return
        }
        let list = WindowManager.enumerateWindows()
        guard let wa = list.first(where: { $0.handle == a }), let wb = list.first(where: { $0.handle == b }) else {
            showAlert("入れ替え対象の窓が見つかりません（閉じられた可能性があります）")
            return
        }
        if let reason = wa.blockingReason {
            showAlert("「\(wa.displayTitle)」: \(reason)")
            return
        }
        if let reason = wb.blockingReason {
            showAlert("「\(wb.displayTitle)」: \(reason)")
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
        } catch {
            showAlert("入れ替えに失敗しました: \(error.localizedDescription)")
        }
    }

    @objc private func applyLayoutToLast(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let kind = placements.placements.first(where: { $0.id == raw }) else { return }
        guard let identity = lastWindowIdentity else {
            showAlert("まだ窓を操作していません", informative: "窓を切り替えるか、配置してから実行してください。")
            return
        }
        guard let w = WindowManager.findWindow(identity) else {
            showAlert("直前の窓が見つかりません", informative: "窓が閉じられた可能性があります。")
            return
        }
        applyLayout(kind, to: w)
    }

    @objc private func moveLastToPreviousDisplay() { moveLast(direction: -1) }
    @objc private func moveLastToNextDisplay() { moveLast(direction: 1) }

    private func moveLast(direction: Int) {
        guard let identity = lastWindowIdentity, let w = WindowManager.findWindow(identity) else {
            showAlert("直前の窓が見つかりません", informative: "窓が閉じられた可能性があります。")
            return
        }
        moveToAdjacentDisplay(w, direction: direction)
    }

    @objc private func undoAction() {
        lastPlacement = nil
        guard let record = undoHistory.pop() else {
            showAlert("取り消せる操作はありません")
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
            showAlert("元に戻せませんでした: \(skipped.joined(separator: " / "))")
            return
        }
        if let first = record.changes.first { lastWindowIdentity = first.identity }
        if !skipped.isEmpty {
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

import AppKit
import Carbon.HIToolbox
import MadoCore
import SwiftUI

@MainActor
final class WindowCycleController {
    private struct Hold {
        let id = UUID()
        let modifiers: NSEvent.ModifierFlags
        let showAfter: TimeInterval
        var display: DisplayInfo
        let onCommit: (ManagedWindow) -> Void
    }

    private var cycle = WindowCycle<ManagedWindow>()
    private var hold: Hold?
    private var loadTask: Task<Void, Never>?
    private var timer: Timer?
    private var panel: WindowCyclePanel?
    private var viewSelection: WindowCycleView.Selection?

    var isActive: Bool { cycle.isActive }

    func step(reverse: Bool, shortcut: Shortcut, onCommit: @escaping (ManagedWindow) -> Void) {
        let direction: WindowCycle<ManagedWindow>.Direction = reverse ? .backward : .forward
        if cycle.isHolding {
            advance(direction)
            return
        }
        cancel()

        guard WindowManager.isAccessibilityTrusted else { return }
        let displays = WindowManager.displays()
        let mouse = NSEvent.mouseLocation
        let mouseDisplay = displays.first { $0.frame.contains(mouse) }
        guard let provisionalDisplay = mouseDisplay ?? displays.first else { return }

        var modifiers: NSEvent.ModifierFlags = []
        if shortcut.modifiers & Shortcut.control != 0 { modifiers.insert(.control) }
        if shortcut.modifiers & Shortcut.option != 0 { modifiers.insert(.option) }
        if shortcut.modifiers & Shortcut.cmd != 0 { modifiers.insert(.command) }
        let hold = Hold(modifiers: modifiers, showAfter: ProcessInfo.processInfo.systemUptime + 0.15,
                        display: provisionalDisplay, onCommit: onCommit)
        self.hold = hold
        cycle.begin(direction)

        let focusedPID = NSWorkspace.shared.frontmostApplication?.processIdentifier
        let primaryHeight = WindowManager.primaryHeight()
        let frontToBack = Self.windowStack(primaryHeight: primaryHeight)
        let visiblePIDs = Set(frontToBack.map(\.pid))
        let apps = WindowManager.applicationSnapshots(visiblePIDs: visiblePIDs)
        captureInput(on: provisionalDisplay)
        guard self.hold?.id == hold.id else { return }

        let id = hold.id
        loadTask = Task.detached(priority: .userInitiated) { [weak self] in
            let snapshot = WindowManager.accessibilitySnapshot(apps: apps, focusedPID: focusedPID, primaryHeight: primaryHeight)
            guard !Task.isCancelled else { return }
            await self?.finishLoading(id: id, windows: snapshot.windows, focused: snapshot.focused,
                                      frontToBack: frontToBack, mouseDisplay: mouseDisplay, displays: displays)
        }
    }

    func cancel() {
        cycle.cancel()
        hold = nil
        loadTask?.cancel()
        loadTask = nil
        releaseInput()
    }

    private func advance(_ direction: WindowCycle<ManagedWindow>.Direction) {
        cycle.step(direction)
        updatePanel()
    }

    private func finishLoading(id: UUID, windows: [ManagedWindow], focused: ManagedWindow?,
                               frontToBack: [SwitcherWindowBounds], mouseDisplay: DisplayInfo?, displays: [DisplayInfo]) {
        guard hold?.id == id else { return }
        loadTask = nil
        guard let display = mouseDisplay
            ?? focused.flatMap({ WindowManager.display(containing: $0.frame, in: displays) })
            ?? displays.first else {
            cancel()
            return
        }
        hold?.display = display

        let eligible = windows.filter { !$0.isMinimized }
        let candidates = eligible.map {
            WindowCycleCandidate(bounds: SwitcherWindowBounds(pid: $0.pid, frame: $0.frame),
                                 accessibilityOrder: $0.accessibilityOrder)
        }
        let focusedIndex = focused.flatMap { current in eligible.firstIndex { CFEqual(current.ax, $0.ax) } }
        let indices = WindowCycleCandidate.orderedIndices(in: candidates, frontToBack: frontToBack,
                                                          focusedIndex: focusedIndex, display: display.frame)
        let target = cycle.load(targets: indices.map { eligible[$0] },
                                focusedIndex: focusedIndex.flatMap { indices.firstIndex(of: $0) })
        if cycle.isHolding {
            updatePanel()
        } else {
            finish(target)
        }
    }

    private func finish(_ target: ManagedWindow?) {
        let onCommit = hold?.onCommit
        cancel()
        if let target { onCommit?(target) }
    }

    private func releaseInput() {
        timer?.invalidate()
        timer = nil
        viewSelection = nil
        let previousPanel = panel
        panel = nil
        previousPanel?.onResignKey = nil
        previousPanel?.orderOut(nil)
    }

    private func checkModifiers(_ modifiers: NSEvent.ModifierFlags) {
        guard let hold, cycle.isHolding else { return }
        if !hold.modifiers.isEmpty, modifiers.contains(hold.modifiers) {
            updatePanel()
        } else {
            let target = cycle.release()
            releaseInput()
            if !cycle.isActive { finish(target) }
        }
    }

    private func updatePanel() {
        guard let hold, let selection = cycle.selection, let panel else { return }
        if !selection.isPresented, ProcessInfo.processInfo.systemUptime >= hold.showAfter,
           !hold.modifiers.isEmpty, NSEvent.modifierFlags.contains(hold.modifiers) {
            cycle.present()
            show(selection, in: panel, on: hold.display)
        }
        if viewSelection?.index != selection.index {
            viewSelection?.index = selection.index
        }
    }

    private func captureInput(on display: DisplayInfo) {
        // Keep a key window while the window list and presentation delay are pending.
        let frame = NSRect(x: display.visibleFrame.midX, y: display.visibleFrame.midY, width: 1, height: 1)
        let panel = WindowCyclePanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
                                     backing: .buffered, defer: false)
        panel.level = .floating
        panel.isFloatingPanel = true
        panel.becomesKeyOnlyIfNeeded = false
        panel.hidesOnDeactivate = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        panel.onStep = { [weak self] direction in self?.advance(direction) }
        panel.onEscape = { [weak self] in self?.cancel() }
        panel.onModifierChange = { [weak self] flags in self?.checkModifiers(flags) }
        panel.onResignKey = { [weak self] in self?.cancel() }

        self.panel = panel
        let timer = Timer(timeInterval: 0.016, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkModifiers(NSEvent.modifierFlags) }
        }
        self.timer = timer
        RunLoop.main.add(timer, forMode: .common)
        panel.makeKeyAndOrderFront(nil)
    }

    private func show(_ selection: WindowCycle<ManagedWindow>.Selection, in panel: WindowCyclePanel,
                      on display: DisplayInfo) {
        let viewSelection = WindowCycleView.Selection(index: selection.index)
        let width = max(0, min(display.visibleFrame.width - 32,
                               CGFloat(min(selection.targets.count, 8)) * 116 + 24))
        let size = NSSize(width: width, height: 138)
        let frame = NSRect(x: display.visibleFrame.midX - size.width / 2,
                           y: display.visibleFrame.midY - size.height / 2,
                           width: size.width, height: size.height)
        panel.setFrame(frame, display: true)
        panel.contentView = NSHostingView(rootView: WindowCycleView(windows: selection.targets,
                                                                   selection: viewSelection))
        panel.hasShadow = true
        self.viewSelection = viewSelection
    }

    private static func windowStack(primaryHeight: CGFloat) -> [SwitcherWindowBounds] {
        guard let windowInfo = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
                as? [[String: Any]] else { return [] }
        return windowInfo.compactMap { info in
            guard (info[kCGWindowLayer as String] as? NSNumber)?.intValue == 0,
                  let pid = (info[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value,
                  let bounds = info[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: bounds) else { return nil }
            let frame = CoordinateConverter.axToAppKit(rect, primaryHeight: primaryHeight)
            return SwitcherWindowBounds(pid: pid, frame: frame)
        }
    }
}

private final class WindowCyclePanel: NSPanel {
    var onStep: ((WindowCycle<ManagedWindow>.Direction) -> Void)?
    var onEscape: (() -> Void)?
    var onModifierChange: ((NSEvent.ModifierFlags) -> Void)?
    var onResignKey: (() -> Void)?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func resignKey() {
        super.resignKey()
        onResignKey?()
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .flagsChanged {
            onModifierChange?(event.modifierFlags)
        } else if event.type == .keyDown {
            switch Int(event.keyCode) {
            case kVK_Escape:
                onEscape?()
                return
            case kVK_LeftArrow, kVK_UpArrow:
                onStep?(.backward)
                return
            case kVK_RightArrow, kVK_DownArrow:
                onStep?(.forward)
                return
            default:
                break
            }
        }
        super.sendEvent(event)
    }
}

private struct WindowCycleView: View {
    final class Selection: ObservableObject {
        @Published var index: Int

        init(index: Int) {
            self.index = index
        }
    }

    let windows: [ManagedWindow]
    @ObservedObject var selection: Selection

    var body: some View {
        VStack(spacing: 8) {
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(windows.indices, id: \.self) { index in
                            tile(windows[index], selected: index == selection.index)
                                .id(index)
                        }
                    }
                }
                .onAppear { proxy.scrollTo(selection.index, anchor: .center) }
                .onChange(of: selection.index) { proxy.scrollTo($0, anchor: .center) }
            }
            Text("← → 選択　 Esc キャンセル")
                .font(.system(size: 11))
                .foregroundStyle(MadoTheme.textSecondary)
        }
        .padding(12)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20))
        .background(MadoTheme.panel, in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(MadoTheme.hairline, lineWidth: 1))
        .accessibilityLabel("ウィンドウ切り替え")
    }

    private func tile(_ window: ManagedWindow, selected: Bool) -> some View {
        VStack(spacing: 5) {
            if let icon = window.icon {
                Image(nsImage: icon).resizable().scaledToFit().frame(width: 42, height: 42)
            } else {
                Image(systemName: "macwindow")
                    .font(.system(size: 25))
                    .frame(width: 42, height: 42)
                    .foregroundStyle(MadoTheme.accent)
            }
            Text(window.displayTitle)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(MadoTheme.textPrimary)
                .lineLimit(1)
            Text(window.appName)
                .font(.system(size: 10))
                .foregroundStyle(MadoTheme.textSecondary)
                .lineLimit(1)
        }
        .padding(.horizontal, 7)
        .frame(width: 108, height: 86)
        .background(selected ? MadoTheme.accentSoft : MadoTheme.card, in: RoundedRectangle(cornerRadius: 11))
        .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(selected ? MadoTheme.accent : MadoTheme.hairline))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

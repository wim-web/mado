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
        let sources: ThumbnailMatching.Sources
        let onCommit: (ManagedWindow) -> Void
    }

    private var cycle = WindowCycle<ManagedWindow>()
    private var hold: Hold?
    private var loadTask: Task<Void, Never>?
    private var thumbnailTask: Task<Void, Never>?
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
        let deadline = ProcessInfo.processInfo.systemUptime + 0.15
        let primaryHeight = WindowManager.primaryHeight()
        let (frontToBack, sources) = Self.windowStack(primaryHeight: primaryHeight)
        let hold = Hold(modifiers: modifiers, showAfter: deadline,
                        display: provisionalDisplay, sources: sources, onCommit: onCommit)
        self.hold = hold
        cycle.begin(direction)

        let focusedPID = NSWorkspace.shared.frontmostApplication?.processIdentifier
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
        thumbnailTask?.cancel()
        thumbnailTask = nil
        let previousPanel = panel
        panel = nil
        previousPanel?.onDismiss = nil
        if previousPanel?.isVisible == true { previousPanel?.orderOut(nil) }
        previousPanel?.contentView = nil
        viewSelection?.images.removeAll()
        viewSelection = nil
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
            show(selection, in: panel, hold: hold)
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
        panel.onDismiss = { [weak self] in self?.cancel() }

        self.panel = panel
        let timer = Timer(timeInterval: 0.016, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkModifiers(NSEvent.modifierFlags) }
        }
        self.timer = timer
        RunLoop.main.add(timer, forMode: .common)
        panel.makeKeyAndOrderFront(nil)
    }

    private func show(_ selection: WindowCycle<ManagedWindow>.Selection, in panel: WindowCyclePanel, hold: Hold) {
        let display = hold.display
        let showsThumbnails = CycleThumbnails.isAvailable
        let viewSelection = WindowCycleView.Selection(index: selection.index)
        let layout = WindowCycleView.Layout(windowCount: selection.targets.count,
                                            availableSize: display.visibleFrame.size,
                                            showsThumbnails: showsThumbnails)
        let size = layout.panelSize
        let frame = NSRect(x: display.visibleFrame.midX - size.width / 2,
                           y: display.visibleFrame.midY - size.height / 2,
                           width: size.width, height: size.height)
        panel.setFrame(frame, display: true)
        panel.contentView = NSHostingView(rootView: WindowCycleView(windows: selection.targets,
                                                                   selection: viewSelection,
                                                                   layout: layout))
        panel.hasShadow = true
        self.viewSelection = viewSelection

        guard showsThumbnails else { return }
        let holdID = hold.id
        let sources = hold.sources
        thumbnailTask = Task { [weak self] in
            guard !Task.isCancelled, self?.hold?.id == holdID, self?.panel?.isVisible == true,
                  let preferredIndex = self?.viewSelection?.index else { return }
            await CycleThumbnails.load(windows: selection.targets, preferredIndex: preferredIndex, sources: sources) { [weak self] index, image in
                guard !Task.isCancelled, let self, self.hold?.id == holdID, self.panel?.isVisible == true else { return }
                self.viewSelection?.images[index] = image
            }
        }
    }

    private static func windowStack(primaryHeight: CGFloat) -> ([SwitcherWindowBounds], ThumbnailMatching.Sources) {
        var sources = ThumbnailMatching.Sources()
        let windowInfo = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
            as? [[String: Any]] ?? []
        let stack = windowInfo.compactMap { info -> SwitcherWindowBounds? in
            guard (info[kCGWindowLayer as String] as? NSNumber)?.intValue == 0,
                  let pid = (info[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value,
                  let bounds = info[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: bounds) else { return nil }
            if let id = (info[kCGWindowNumber as String] as? NSNumber)?.uint32Value {
                sources.insert(id: id, pid: pid, frame: rect)
            }
            let frame = CoordinateConverter.axToAppKit(rect, primaryHeight: primaryHeight)
            return SwitcherWindowBounds(pid: pid, frame: frame)
        }
        return (stack, sources)
    }
}

private final class WindowCyclePanel: NSPanel {
    var onStep: ((WindowCycle<ManagedWindow>.Direction) -> Void)?
    var onEscape: (() -> Void)?
    var onModifierChange: ((NSEvent.ModifierFlags) -> Void)?
    var onDismiss: (() -> Void)?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func resignKey() {
        super.resignKey()
        onDismiss?()
    }

    override func orderOut(_ sender: Any?) {
        let onDismiss = onDismiss
        self.onDismiss = nil
        super.orderOut(sender)
        onDismiss?()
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

struct WindowCycleView: View {
    @MainActor
    final class Selection: ObservableObject {
        @Published var index: Int
        @Published var images: [Int: NSImage]

        init(index: Int, images: [Int: NSImage] = [:]) {
            self.index = index
            self.images = images
        }
    }

    struct Layout {
        enum Content {
            case thumbnails(columns: Int, previewSize: CGSize)
            case icons
        }

        static let padding: CGFloat = 12
        static let spacing: CGFloat = 8
        static let tilePadding: CGFloat = 8
        static let titleHeight: CGFloat = 28

        let content: Content
        let panelSize: CGSize
        let viewportHeight: CGFloat
        let footerHeight: CGFloat
        let showsPermissionHint: Bool

        init(windowCount: Int, availableSize: CGSize, showsThumbnails: Bool) {
            let maxWidth = max(1, availableSize.width - 32)
            let maxHeight = max(1, availableSize.height - 32)
            let padding = Self.padding * 2
            let spacing = Self.spacing
            if #available(macOS 14.0, *) {
                showsPermissionHint = !showsThumbnails
            } else {
                showsPermissionHint = false
            }
            footerHeight = showsPermissionHint ? 29 : 14
            let chromeHeight = padding + spacing + footerHeight
            let heightBudget = max(1, maxHeight - chromeHeight)

            let width: CGFloat
            if showsThumbnails {
                let tilePadding = Self.tilePadding * 2
                let tileChromeHeight = tilePadding + spacing + Self.titleHeight
                let tileWidth = max(1, min(220 + tilePadding, maxWidth - padding))
                let columnsThatFit = Int((max(0, maxWidth - padding) + spacing) / (tileWidth + spacing))
                let columns = max(1, min(windowCount, columnsThatFit, 5))
                let rowCount = max(1, (windowCount + columns - 1) / columns)
                let previewWidth = max(1, tileWidth - tilePadding)
                let previewHeight = max(1, min(floor(previewWidth * 140 / 220), heightBudget - tileChromeHeight))
                let tileHeight = previewHeight + tileChromeHeight
                let rowsThatFit = Int((heightBudget + spacing) / (tileHeight + spacing))
                let rows = max(1, min(rowCount, rowsThatFit, 3))
                let previewSize = CGSize(width: previewWidth, height: previewHeight)
                content = .thumbnails(columns: columns, previewSize: previewSize)
                width = CGFloat(columns) * (tileWidth + spacing) - spacing + padding
                viewportHeight = min(heightBudget, CGFloat(rows) * (tileHeight + spacing) - spacing)
            } else {
                content = .icons
                width = max(showsPermissionHint ? 256 : 0, CGFloat(min(windowCount, 8)) * 116 + padding)
                viewportHeight = min(heightBudget, 86)
            }
            panelSize = CGSize(width: min(maxWidth, width), height: min(maxHeight, viewportHeight + chromeHeight))
        }
    }

    let windows: [ManagedWindow]
    @ObservedObject var selection: Selection
    let layout: Layout

    var body: some View {
        VStack(spacing: Layout.spacing) {
            ScrollViewReader { proxy in
                Group {
                    switch layout.content {
                    case let .thumbnails(columns, previewSize):
                        let tileWidth = previewSize.width + Layout.tilePadding * 2
                        let grid = Array(repeating: GridItem(.fixed(tileWidth), spacing: Layout.spacing),
                                         count: columns)
                        ScrollView(.vertical, showsIndicators: false) {
                            LazyVGrid(columns: grid, alignment: .leading, spacing: Layout.spacing) {
                                ForEach(windows.indices, id: \.self) { index in
                                    thumbnailTile(windows[index], image: selection.images[index],
                                                  size: previewSize, selected: index == selection.index)
                                        .id(index)
                                }
                            }
                        }
                    case .icons:
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: Layout.spacing) {
                                ForEach(windows.indices, id: \.self) { index in
                                    iconTile(windows[index], selected: index == selection.index)
                                        .id(index)
                                }
                            }
                            .frame(minWidth: max(0, layout.panelSize.width - Layout.padding * 2))
                        }
                    }
                }
                .onAppear { proxy.scrollTo(selection.index, anchor: .center) }
                .onChange(of: selection.index) { proxy.scrollTo($0, anchor: .center) }
            }
            .frame(height: layout.viewportHeight)
            VStack(spacing: 2) {
                Text("← → 選択　 Esc キャンセル")
                    .font(.system(size: 11))
                if layout.showsPermissionHint {
                    Text("サムネイルの許可は「設定 → 権限と使い方」")
                        .font(.system(size: 10))
                }
            }
            .lineLimit(1)
            .foregroundStyle(MadoTheme.textSecondary)
            .frame(height: layout.footerHeight)
        }
        .padding(Layout.padding)
        .frame(width: layout.panelSize.width, height: layout.panelSize.height)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20))
        .background(MadoTheme.panel, in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(MadoTheme.hairline, lineWidth: 1))
        .accessibilityLabel("ウィンドウ切り替え")
    }

    private func thumbnailTile(_ window: ManagedWindow, image: NSImage?, size: CGSize, selected: Bool) -> some View {
        card(selected: selected) {
            VStack(spacing: Layout.spacing) {
                ZStack {
                    MadoTheme.panelSolid
                    if let image {
                        Image(nsImage: image).resizable().scaledToFit()
                    } else {
                        appIcon(window, size: 52)
                    }
                }
                .frame(width: size.width, height: size.height)
                .clipShape(RoundedRectangle(cornerRadius: 7))
                .accessibilityHidden(true)

                HStack(spacing: 7) {
                    appIcon(window, size: Layout.titleHeight)
                    VStack(alignment: .leading, spacing: 2) {
                        labels(window, titleSize: 12)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(width: size.width, height: Layout.titleHeight)
            }
            .padding(Layout.tilePadding)
        }
    }

    private func iconTile(_ window: ManagedWindow, selected: Bool) -> some View {
        card(selected: selected) {
            VStack(spacing: 5) {
                appIcon(window, size: 42)
                labels(window, titleSize: 11)
            }
            .padding(.horizontal, 7)
            .frame(width: 108, height: 86)
        }
    }

    @ViewBuilder
    private func appIcon(_ window: ManagedWindow, size: CGFloat) -> some View {
        Group {
            if let icon = window.icon {
                Image(nsImage: icon).resizable().scaledToFit()
            } else {
                Image(systemName: "macwindow")
                    .font(.system(size: size * 0.6))
                    .foregroundStyle(MadoTheme.accent)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func labels(_ window: ManagedWindow, titleSize: CGFloat) -> some View {
        Text(window.displayTitle)
            .font(.system(size: titleSize, weight: .semibold))
            .foregroundStyle(MadoTheme.textPrimary)
            .lineLimit(1)
        Text(window.appName)
            .font(.system(size: 10))
            .foregroundStyle(MadoTheme.textSecondary)
            .lineLimit(1)
    }

    private func card<Content: View>(selected: Bool, @ViewBuilder content: () -> Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 11)
        return content()
            .background(selected ? MadoTheme.accentSoft : MadoTheme.card, in: shape)
            .overlay(shape.strokeBorder(selected ? MadoTheme.accent : MadoTheme.hairline, lineWidth: selected ? 2 : 1))
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

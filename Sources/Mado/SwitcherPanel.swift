import AppKit
import SwiftUI
import MadoCore

// MARK: - Palette

enum MadoTheme {
    static let accent = Color.adaptive(
        light: NSColor(srgbRed: 0.18, green: 0.52, blue: 1.0, alpha: 1),
        dark: NSColor(srgbRed: 0.36, green: 0.66, blue: 1.0, alpha: 1))
    static let accentSoft = Color.adaptive(
        light: NSColor(srgbRed: 0.86, green: 0.93, blue: 1.0, alpha: 1),
        dark: NSColor(srgbRed: 0.16, green: 0.30, blue: 0.48, alpha: 1))
    static let panel = Color.adaptive(
        light: NSColor(srgbRed: 0.94, green: 0.97, blue: 1.0, alpha: 0.78),
        dark: NSColor(srgbRed: 0.13, green: 0.16, blue: 0.20, alpha: 0.78))
    static let panelSolid = Color.adaptive(
        light: NSColor(srgbRed: 0.95, green: 0.98, blue: 1.0, alpha: 1),
        dark: NSColor(srgbRed: 0.12, green: 0.14, blue: 0.18, alpha: 1))
    static let card = Color.adaptive(
        light: NSColor(white: 1.0, alpha: 0.62),
        dark: NSColor(white: 1.0, alpha: 0.08))
    static let rowSelected = Color.adaptive(
        light: NSColor(white: 0.45, alpha: 0.14),
        dark: NSColor(white: 1.0, alpha: 0.14))
    static let rowHover = Color.adaptive(
        light: NSColor(white: 0.45, alpha: 0.07),
        dark: NSColor(white: 1.0, alpha: 0.06))
    static let hairline = Color.adaptive(
        light: NSColor(white: 1.0, alpha: 0.85),
        dark: NSColor(white: 1.0, alpha: 0.16))
    static let textPrimary = Color.adaptive(
        light: NSColor(srgbRed: 0.10, green: 0.12, blue: 0.16, alpha: 1),
        dark: NSColor(white: 0.96, alpha: 1))
    static let textSecondary = Color.adaptive(
        light: NSColor(srgbRed: 0.42, green: 0.46, blue: 0.54, alpha: 1),
        dark: NSColor(white: 0.72, alpha: 1))
    static let textTertiary = Color.adaptive(
        light: NSColor(srgbRed: 0.56, green: 0.60, blue: 0.68, alpha: 1),
        dark: NSColor(white: 0.55, alpha: 1))
    static let skyTop = Color.adaptive(
        light: NSColor(srgbRed: 0.78, green: 0.90, blue: 1.0, alpha: 1),
        dark: NSColor(srgbRed: 0.20, green: 0.33, blue: 0.48, alpha: 1))
    static let skyBottom = Color.adaptive(
        light: NSColor(srgbRed: 0.91, green: 0.95, blue: 1.0, alpha: 1),
        dark: NSColor(srgbRed: 0.11, green: 0.16, blue: 0.24, alpha: 1))
    static let keyCap = Color.adaptive(
        light: NSColor(white: 1.0, alpha: 0.85),
        dark: NSColor(white: 1.0, alpha: 0.12))
    static let danger = Color.adaptive(
        light: NSColor(srgbRed: 0.93, green: 0.45, blue: 0.20, alpha: 1),
        dark: NSColor(srgbRed: 1.0, green: 0.62, blue: 0.36, alpha: 1))
    static let success = Color.adaptive(
        light: NSColor(srgbRed: 0.16, green: 0.62, blue: 0.42, alpha: 1),
        dark: NSColor(srgbRed: 0.36, green: 0.82, blue: 0.60, alpha: 1))
}

extension Color {
    static func adaptive(light: NSColor, dark: NSColor) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
        })
    }
}

final class SwitcherModel: ObservableObject {
    @Published var windows: [ManagedWindow] = []
    @Published var searchText: String = "" {
        didSet {
            if oldValue != searchText { selectedIndex = 0 }
        }
    }
    @Published var selectedIndex: Int = 0
    @Published var trusted: Bool = WindowManager.isAccessibilityTrusted
    @Published var statusMessage: String = ""
    @Published var statusIsError: Bool = false
    @Published var swapAnchor: WindowIdentity?
    @Published var focusToken: Int = 0
    @Published var hint: String = ""
    @Published var placements = PlacementSettings()
    @Published var unavailable: Set<String> = []

    var onRaise: ((ManagedWindow) -> Void)?
    var onLayout: ((Placement, ManagedWindow) -> Void)?
    var onSwap: ((WindowIdentity, WindowIdentity) -> Void)?
    var onUndo: (() -> Void)?
    var onClose: (() -> Void)?
    var onOpenSettings: (() -> Void)?
    var onPreferences: (() -> Void)?
    var onRefresh: (() -> Void)?
    var onNextDisplay: ((ManagedWindow, Int) -> Void)?
    var onFocus: ((ManagedWindow) -> Void)?

    var filtered: [ManagedWindow] {
        let terms = searchText.lowercased().split(whereSeparator: { $0.isWhitespace }).map(String.init)
        guard !terms.isEmpty else { return windows }
        return windows.filter { w in
            let hay = (w.appName + " " + w.title).lowercased()
            return terms.allSatisfy { hay.contains($0) }
        }
    }

    var selectedWindow: ManagedWindow? {
        let list = filtered
        guard list.indices.contains(selectedIndex) else { return nil }
        return list[selectedIndex]
    }

    func clampSelection() {
        let count = filtered.count
        if count == 0 { selectedIndex = 0 }
        else { selectedIndex = min(max(0, selectedIndex), count - 1) }
    }

    func moveSelection(by delta: Int) {
        let count = filtered.count
        guard count > 0 else { return }
        selectedIndex = (selectedIndex + delta + count) % count
    }

    func select(_ window: ManagedWindow) {
        if let idx = filtered.firstIndex(where: { $0.identity == window.identity }) {
            selectedIndex = idx
        }
    }

    func reload(select identity: WindowIdentity? = nil) {
        trusted = WindowManager.isAccessibilityTrusted
        let previous = identity ?? selectedWindow?.identity
        windows = WindowManager.enumerateWindows()
        if let previous, let idx = filtered.firstIndex(where: { $0.identity == previous }) {
            selectedIndex = idx
        } else {
            clampSelection()
        }
        if let anchor = swapAnchor, !windows.contains(where: { $0.identity == anchor }) {
            swapAnchor = nil
        }
    }

    func setStatus(_ message: String, error: Bool = false) {
        statusMessage = message
        statusIsError = error
    }

    func activateSelectedWindow() {
        guard let window = selectedWindow else { return }
        if swapAnchor == nil {
            onRaise?(window)
        } else {
            toggleSwapAnchor()
        }
    }

    func toggleSwapAnchor() {
        guard let window = selectedWindow else { return }
        if swapAnchor == window.identity {
            swapAnchor = nil
            setStatus("入れ替えをキャンセルしました")
            return
        }
        if let reason = window.blockingReason {
            setStatus(reason, error: true)
            return
        }
        if let anchor = swapAnchor, windows.contains(where: { $0.identity == anchor }) {
            swapAnchor = nil
            onSwap?(anchor, window.identity)
        } else {
            swapAnchor = window.identity
            setStatus("入れ替え先の窓をクリックするか、選んで Return を押してください")
        }
    }
}

// MARK: - Layout glyphs & buttons

struct LayoutGlyph: View {
    let placement: Placement
    var highlighted: Bool = false

    var body: some View {
        GeometryReader { geo in
            let inset: CGFloat = 3
            let w = max(1, geo.size.width - inset * 2)
            let h = max(1, geo.size.height - inset * 2)
            let r = placement.glyphRect
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(MadoTheme.card)
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(highlighted ? MadoTheme.accent : MadoTheme.accent.opacity(0.82))
                    .frame(width: w * r.width, height: h * r.height)
                    .offset(x: inset + w * r.minX, y: inset + h * (1 - r.minY - r.height))
                    .animation(.easeOut(duration: 0.12), value: highlighted)
            }
        }
    }
}

struct KeyHint: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.system(size: 10.5, weight: .medium, design: .rounded))
            .foregroundStyle(MadoTheme.textSecondary)
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(MadoTheme.keyCap))
            .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).stroke(MadoTheme.textTertiary.opacity(0.25), lineWidth: 0.7))
    }
}

struct LayoutButton: View {
    let placement: Placement
    let shortcut: Shortcut?
    let unavailable: Bool
    let enabled: Bool
    let action: () -> Void
    let onHover: (Bool) -> Void
    @State private var hovering = false

    private var shortcutText: String { shortcut?.display ?? "未設定" }

    private var help: String {
        if unavailable {
            return "\(placement.title)（\(shortcutText) はグローバルで使用できません）"
        }
        return "\(placement.title)（\(shortcutText)）"
    }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                LayoutGlyph(placement: placement, highlighted: hovering && enabled)
                    .frame(width: 44, height: 30)
                Text(placement.title)
                    .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(MadoTheme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                HStack(spacing: 3) {
                    if unavailable {
                        Image(systemName: "exclamationmark.circle")
                    }
                    Text(shortcutText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .font(.system(size: 9, weight: .medium, design: .monospaced))
                .foregroundStyle(unavailable ? MadoTheme.danger : MadoTheme.textSecondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(hovering && enabled ? MadoTheme.accentSoft : MadoTheme.card.opacity(0.75))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(hovering && enabled ? MadoTheme.accent.opacity(0.6) : MadoTheme.hairline.opacity(0.55), lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .scaleEffect(hovering && enabled ? 1.03 : 1)
            .animation(.easeOut(duration: 0.13), value: hovering)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.4)
        .onHover { inside in
            hovering = inside
            onHover(inside && enabled)
        }
        .help(help)
        .accessibilityLabel(help)
    }
}

// MARK: - Mini desktop diagram

struct MiniDesktop: View {
    let window: ManagedWindow
    let rect: CGRect
    let isPlacementPreview: Bool

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            let inset: CGFloat = 5
            let diagramWidth = max(1, size.width - inset * 2)
            let diagramHeight = max(1, size.height - inset * 2)
            let windowWidth = max(1, diagramWidth * rect.width)
            let windowHeight = max(1, diagramHeight * rect.height)
            ZStack {
                // Wallpaper
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(LinearGradient(colors: [MadoTheme.skyTop, MadoTheme.skyBottom], startPoint: .topLeading, endPoint: .bottomTrailing))
                // Soft clouds
                cloud(width: size.width * 0.30).position(x: size.width * 0.22, y: size.height * 0.28)
                cloud(width: size.width * 0.22).position(x: size.width * 0.78, y: size.height * 0.66)
                cloud(width: size.width * 0.16).position(x: size.width * 0.62, y: size.height * 0.20)
                // Miniature window
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(Color.white.opacity(0.92))
                    .overlay(alignment: .topLeading) {
                        if windowWidth >= 25, windowHeight >= 12 {
                            HStack(spacing: 2.5) {
                                Circle().fill(Color(.sRGB, red: 1.0, green: 0.42, blue: 0.38)).frame(width: 4, height: 4)
                                Circle().fill(Color(.sRGB, red: 1.0, green: 0.76, blue: 0.25)).frame(width: 4, height: 4)
                                Circle().fill(Color(.sRGB, red: 0.30, green: 0.80, blue: 0.38)).frame(width: 4, height: 4)
                            }
                            .padding(4)
                        }
                    }
                    .overlay(alignment: .bottomTrailing) {
                        if let icon = window.icon, windowWidth >= 22, windowHeight >= 33 {
                            Image(nsImage: icon).resizable().frame(width: 16, height: 16)
                                .padding(3)
                        }
                    }
                    .overlay(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .stroke(isPlacementPreview ? MadoTheme.accent : Color.white.opacity(0.6), lineWidth: isPlacementPreview ? 1.6 : 1)
                    )
                    .shadow(color: Color.black.opacity(0.18), radius: 4, y: 2)
                    .frame(width: windowWidth, height: windowHeight)
                    .position(x: inset + rect.midX * diagramWidth, y: inset + (1 - rect.midY) * diagramHeight)
                    .animation(.spring(response: 0.28, dampingFraction: 0.78), value: rect)
                // Little desktop dock dot
                Capsule()
                    .fill(Color.white.opacity(0.55))
                    .frame(width: size.width * 0.22, height: 4)
                    .position(x: size.width * 0.5, y: size.height - 7)
            }
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.white.opacity(0.55), lineWidth: 1))
            .shadow(color: Color.black.opacity(0.10), radius: 6, y: 3)
        }
    }

    private func cloud(width: CGFloat) -> some View {
        ZStack {
            Capsule().fill(Color.white.opacity(0.42)).frame(width: width, height: width * 0.26)
            Circle().fill(Color.white.opacity(0.42)).frame(width: width * 0.42, height: width * 0.42).offset(x: -width * 0.12, y: -width * 0.10)
            Circle().fill(Color.white.opacity(0.42)).frame(width: width * 0.32, height: width * 0.32).offset(x: width * 0.12, y: -width * 0.07)
        }
        .blur(radius: 0.6)
    }
}

// MARK: - Main switcher view

struct SwitcherView: View {
    @ObservedObject var model: SwitcherModel
    @FocusState private var searchFocused: Bool
    @State private var hoveredPlacement: Placement?

    var body: some View {
        Group {
            if !model.trusted {
                permissionView
            } else {
                mainView
            }
        }
        .frame(width: 880, height: 580)
        .background(Color.clear)
        .onAppear { focusSearch() }
        .onChange(of: model.focusToken) { _ in focusSearch() }
        .onChange(of: model.selectedWindow?.isMovable) { movable in
            if movable != true { hoveredPlacement = nil }
        }
        .onChange(of: model.placements) { _ in hoveredPlacement = nil }
    }

    private func focusSearch() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.03) {
            searchFocused = true
        }
    }

    // MARK: Permission

    private var permissionView: some View {
        VStack(spacing: 18) {
            ZStack {
                Circle()
                    .fill(LinearGradient(colors: [Color(.sRGB, red: 0.70, green: 0.62, blue: 1.0), Color(.sRGB, red: 1.0, green: 0.72, blue: 0.78), Color(.sRGB, red: 1.0, green: 0.84, blue: 0.68)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 92, height: 92)
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 38, weight: .medium))
                    .foregroundStyle(.white)
            }
            .shadow(color: Color.black.opacity(0.12), radius: 10, y: 5)
            Text("アクセシビリティの許可が必要です")
                .font(.system(size: 22, weight: .bold, design: .rounded))
                .foregroundStyle(MadoTheme.textPrimary)
            Text("Mado はウィンドウの一覧取得、切り替え、位置やサイズの変更にアクセシビリティを使用します。")
                .font(.system(size: 13, design: .rounded))
                .foregroundStyle(MadoTheme.textSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 540)
            HStack(spacing: 12) {
                Button {
                    model.onOpenSettings?()
                } label: {
                    Text("システム設定を開いて許可…")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .padding(.horizontal, 16).padding(.vertical, 8)
                        .background(Capsule().fill(MadoTheme.accent))
                        .foregroundStyle(.white)
                }
                .buttonStyle(.plain)
                Button {
                    model.onRefresh?()
                } label: {
                    Text("再確認")
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .padding(.horizontal, 14).padding(.vertical, 8)
                        .background(Capsule().fill(MadoTheme.card))
                        .foregroundStyle(MadoTheme.textPrimary)
                }
                .buttonStyle(.plain)
                Button {
                    model.onClose?()
                } label: {
                    Text("閉じる")
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(MadoTheme.textSecondary)
                        .padding(.horizontal, 10).padding(.vertical, 8)
                }
                .buttonStyle(.plain)
            }
            Text("「プライバシーとセキュリティ」→「アクセシビリティ」で Mado をオンにしてください。")
                .font(.system(size: 11.5, design: .rounded))
                .foregroundStyle(MadoTheme.textTertiary)
        }
        .padding(36)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            ZStack {
                RoundedRectangle(cornerRadius: 25, style: .continuous).fill(.ultraThinMaterial)
                RoundedRectangle(cornerRadius: 25, style: .continuous).fill(MadoTheme.panel)
            }
        )
        .overlay(RoundedRectangle(cornerRadius: 25, style: .continuous).stroke(MadoTheme.hairline, lineWidth: 1.2))
        .overlay(alignment: .topTrailing) {
            settingsButton
                .padding(14)
        }
        .padding(10)
        .shadow(color: Color.black.opacity(0.16), radius: 22, y: 10)
    }

    // MARK: Main

    private var mainView: some View {
        HStack(alignment: .top, spacing: 14) {
            listPanel
                .frame(width: 392)
            detailPanel
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(10)
    }

    private var listPanel: some View {
        VStack(spacing: 0) {
            // Search capsule + round tool buttons
            HStack(spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(MadoTheme.textSecondary)
                    TextField("検索…", text: $model.searchText)
                        .textFieldStyle(.plain)
                        .font(.system(size: 14, weight: .regular, design: .rounded))
                        .foregroundStyle(MadoTheme.textPrimary)
                        .focused($searchFocused)
                    if !model.searchText.isEmpty {
                        Button {
                            model.searchText = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(MadoTheme.textTertiary)
                        }
                        .buttonStyle(.plain)
                    }
                    Text("\(model.filtered.count)")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(MadoTheme.textTertiary)
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(Capsule().fill(MadoTheme.card))
                }
                .padding(.horizontal, 14)
                .frame(height: 40)
                .background(Capsule().fill(MadoTheme.card.opacity(1.1)))
                .overlay(Capsule().stroke(Color.white.opacity(0.5), lineWidth: 1))
                .shadow(color: Color.black.opacity(0.05), radius: 4, y: 2)

                roundToolButton("arrow.clockwise", help: "一覧を更新") {
                    model.reload()
                    model.setStatus("一覧を更新しました")
                }
                roundToolButton("arrow.left.arrow.right", help: "入れ替え", active: model.swapAnchor != nil) {
                    model.toggleSwapAnchor()
                }
                settingsButton
            }
            .padding(.horizontal, 14)
            .padding(.top, 14)
            .padding(.bottom, 8)

            windowList

            // Footer key hints
            HStack(spacing: 6) {
                KeyHint(text: "↑↓")
                Text("選択").footerStyle()
                KeyHint(text: "↩")
                Text(model.swapAnchor == nil ? "前面へ" : "入れ替え").footerStyle()
                Spacer(minLength: 0)
                KeyHint(text: "esc")
                Text("閉じる").footerStyle()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 11)
            .background(Color.white.opacity(0.001))
        }
        .background(
            ZStack {
                RoundedRectangle(cornerRadius: 25, style: .continuous).fill(.ultraThinMaterial)
                RoundedRectangle(cornerRadius: 25, style: .continuous).fill(MadoTheme.panel)
            }
        )
        .overlay(RoundedRectangle(cornerRadius: 25, style: .continuous).stroke(MadoTheme.hairline, lineWidth: 1.2))
        .clipShape(RoundedRectangle(cornerRadius: 25, style: .continuous))
        .shadow(color: Color.black.opacity(0.14), radius: 20, y: 9)
    }

    private var settingsButton: some View {
        roundToolButton("gearshape", help: "Mado の設定（⌘,）") {
            model.onPreferences?()
        }
    }

    private func roundToolButton(_ symbol: String, help: String, active: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(active ? Color.white : MadoTheme.textSecondary)
                .frame(width: 40, height: 40)
                .background(Circle().fill(active ? MadoTheme.accent : MadoTheme.card))
                .overlay(Circle().stroke(Color.white.opacity(0.55), lineWidth: 1))
                .shadow(color: Color.black.opacity(0.05), radius: 4, y: 2)
        }
        .buttonStyle(.plain)
        .help(help)
        .accessibilityLabel(help)
    }

    private var windowList: some View {
        Group {
            if model.filtered.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "macwindow")
                        .font(.system(size: 32, weight: .light))
                        .foregroundStyle(MadoTheme.textTertiary)
                    Text(model.windows.isEmpty ? "操作できるウィンドウがありません" : "一致するウィンドウがありません")
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(MadoTheme.textSecondary)
                    if model.windows.isEmpty {
                        Text("ほかのアプリの通常ウィンドウを開いてから再確認してください。")
                            .font(.system(size: 11.5, design: .rounded))
                            .foregroundStyle(MadoTheme.textTertiary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 24)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { proxy in
                    ScrollView(.vertical, showsIndicators: false) {
                        LazyVStack(spacing: 2) {
                            ForEach(Array(model.filtered.enumerated()), id: \.element.id) { index, window in
                                WindowRow(window: window,
                                          selected: index == model.selectedIndex,
                                          swapAnchor: model.swapAnchor,
                                          onSelect: { model.selectedIndex = index },
                                          onActivate: {
                                              model.selectedIndex = index
                                              model.activateSelectedWindow()
                                          })
                                .id(window.id)
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                    }
                    .onChange(of: model.selectedIndex) { _ in
                        if let w = model.selectedWindow {
                            withAnimation(.easeOut(duration: 0.12)) { proxy.scrollTo(w.id, anchor: .center) }
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func placementDetails(for window: ManagedWindow) -> (frame: CGRect, display: DisplayInfo?, diagramRect: CGRect) {
        let display = WindowManager.display(containing: window.frame, in: WindowManager.displays())
        guard let display else {
            return (window.frame, nil, hoveredPlacement?.glyphRect ?? CGRect(x: 0.2, y: 0.2, width: 0.6, height: 0.6))
        }
        let visible = display.visibleFrame
        let frame = hoveredPlacement?.frame(visibleFrame: visible, currentFrame: window.frame) ?? window.frame
        let diagramRect = CGRect(
            x: (frame.minX - visible.minX) / max(1, visible.width),
            y: (frame.minY - visible.minY) / max(1, visible.height),
            width: frame.width / max(1, visible.width),
            height: frame.height / max(1, visible.height)
        )
        return (frame, display, diagramRect)
    }

    private var detailPanel: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let w = model.selectedWindow {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 11) {
                        if let icon = w.icon {
                            Image(nsImage: icon).resizable().interpolation(.high).frame(width: 36, height: 36)
                        } else {
                            Image(systemName: "macwindow").font(.system(size: 26)).foregroundStyle(MadoTheme.textSecondary).frame(width: 36, height: 36)
                        }
                        VStack(alignment: .leading, spacing: 1) {
                            Text(w.appName)
                                .font(.system(size: 11, weight: .medium, design: .rounded))
                                .foregroundStyle(MadoTheme.textSecondary)
                                .lineLimit(1)
                            Text(w.displayTitle)
                                .font(.system(size: 15, weight: .semibold, design: .rounded))
                                .foregroundStyle(MadoTheme.textPrimary)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 4)
                    }

                    let target = placementDetails(for: w)
                    HStack(spacing: 12) {
                        MiniDesktop(window: w, rect: target.diagramRect, isPlacementPreview: hoveredPlacement != nil)
                            .frame(width: 150, height: 96)
                        VStack(alignment: .leading, spacing: 5) {
                            Text(hoveredPlacement == nil ? "現在の配置" : "配置先")
                                .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                                .foregroundStyle(MadoTheme.textTertiary)
                            Text(hoveredPlacement?.title ?? "選んだ窓の位置")
                                .font(.system(size: 13, weight: .semibold, design: .rounded))
                                .foregroundStyle(MadoTheme.textPrimary)
                            Text(String(format: "位置 (%d, %d) ・ サイズ %d × %d", Int(target.frame.minX), Int(target.frame.minY), Int(target.frame.width), Int(target.frame.height)))
                                .font(.system(size: 10, weight: .regular, design: .monospaced))
                                .foregroundStyle(MadoTheme.textSecondary)
                                .lineLimit(2)
                                .fixedSize(horizontal: false, vertical: true)
                            if let name = target.display?.name {
                                Label(hoveredPlacement == nil ? "画面: \(name)" : "配置先の画面: \(name)", systemImage: "display")
                                    .font(.system(size: 10, weight: .medium, design: .rounded))
                                    .foregroundStyle(MadoTheme.textSecondary)
                                    .lineLimit(1)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(MadoTheme.card.opacity(0.8)))
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(MadoTheme.hairline.opacity(0.6), lineWidth: 1))

                    if let reason = w.blockingReason {
                        Label(reason, systemImage: "exclamationmark.triangle.fill")
                            .font(.system(size: 11.5, weight: .medium, design: .rounded))
                            .foregroundStyle(MadoTheme.danger)
                            .padding(9)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(MadoTheme.danger.opacity(0.12)))
                    }

                    placementGrid(for: w)

                    HStack(spacing: 8) {
                        Button {
                            model.onRaise?(w)
                        } label: {
                            Label("前面へ", systemImage: "arrow.up.forward.app")
                                .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                                .background(Capsule().fill(MadoTheme.accent))
                                .foregroundStyle(.white)
                        }
                        .buttonStyle(.plain)
                        Button {
                            model.toggleSwapAnchor()
                        } label: {
                            Label(model.swapAnchor == w.identity ? "入れ替え解除" : (model.swapAnchor == nil ? "入れ替え元に" : "この窓と入れ替える"),
                                  systemImage: "arrow.left.arrow.right")
                                .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                                .background(Capsule().fill(MadoTheme.card))
                                .foregroundStyle(MadoTheme.textPrimary)
                                .overlay(Capsule().stroke(MadoTheme.hairline.opacity(0.6), lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                        .disabled(!w.isMovable && model.swapAnchor == nil)
                    }

                    HStack(spacing: 6) {
                        smallAction("前の画面", "arrow.left.to.line", enabled: w.isMovable && WindowManager.displays().count > 1) {
                            model.onNextDisplay?(w, -1)
                        }
                        smallAction("隣の画面", "arrow.right.to.line", enabled: w.isMovable && WindowManager.displays().count > 1) {
                            model.onNextDisplay?(w, 1)
                        }
                        smallAction("元に戻す", "arrow.uturn.backward", enabled: true) {
                            model.onUndo?()
                        }
                        smallAction("フォーカス", "circle.dashed", enabled: w.isMovable) {
                            model.onFocus?(w)
                        }
                    }

                    HStack(spacing: 5) {
                        KeyHint(text: "⌃⌥X")
                        Text("入れ替え").footerStyle()
                        Spacer(minLength: 6)
                        KeyHint(text: "⌃⌥F")
                        Text("フォーカス").footerStyle()
                        Spacer(minLength: 6)
                        KeyHint(text: "⌘Z")
                        Text("元に戻す").footerStyle()
                    }
                    .padding(.top, 1)

                    if let anchor = model.swapAnchor {
                        let anchorTitle = model.windows.first(where: { $0.identity == anchor })?.displayTitle ?? "?"
                        Label("入れ替え元: \(anchorTitle)", systemImage: "arrow.left.arrow.right.circle.fill")
                            .font(.system(size: 11, weight: .medium, design: .rounded))
                            .foregroundStyle(MadoTheme.accent)
                            .lineLimit(1)
                            .padding(.horizontal, 10).padding(.vertical, 5)
                            .background(Capsule().fill(MadoTheme.accentSoft))
                    }
                }
                .padding(16)
            } else {
                VStack(spacing: 10) {
                    Image(systemName: "macwindow.on.rectangle")
                        .font(.system(size: 30, weight: .light))
                        .foregroundStyle(MadoTheme.textTertiary)
                    Text("窓を選択してください")
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(MadoTheme.textSecondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            // Status / hint
            if !model.statusMessage.isEmpty || !model.hint.isEmpty {
                VStack(alignment: .leading, spacing: 5) {
                    if !model.statusMessage.isEmpty {
                        HStack(alignment: .top, spacing: 6) {
                            Image(systemName: model.statusIsError ? "exclamationmark.circle.fill" : "checkmark.circle.fill")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(model.statusIsError ? MadoTheme.danger : MadoTheme.success)
                            Text(model.statusMessage)
                                .font(.system(size: 11.5, weight: .medium, design: .rounded))
                                .foregroundStyle(MadoTheme.textPrimary)
                                .lineLimit(2)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .help(model.statusMessage)
                        .padding(.horizontal, 11).padding(.vertical, 8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill((model.statusIsError ? MadoTheme.danger : MadoTheme.success).opacity(0.13)))
                    }
                    if !model.hint.isEmpty {
                        Text(model.hint)
                            .font(.system(size: 10.5, design: .rounded))
                            .foregroundStyle(MadoTheme.textSecondary)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 12)
            }
        }
        .background(
            ZStack {
                RoundedRectangle(cornerRadius: 25, style: .continuous).fill(.ultraThinMaterial)
                RoundedRectangle(cornerRadius: 25, style: .continuous).fill(MadoTheme.panel)
            }
        )
        .overlay(RoundedRectangle(cornerRadius: 25, style: .continuous).stroke(MadoTheme.hairline, lineWidth: 1.2))
        .clipShape(RoundedRectangle(cornerRadius: 25, style: .continuous))
        .shadow(color: Color.black.opacity(0.14), radius: 20, y: 9)
    }

    private func placementGrid(for window: ManagedWindow) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text("配置先")
                    .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(MadoTheme.textSecondary)
                Spacer()
                Text("ポインタを重ねて移動先を確認")
                    .font(.system(size: 10, design: .rounded))
                    .foregroundStyle(MadoTheme.textTertiary)
            }
            ScrollView(.vertical) {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 5), spacing: 6) {
                    ForEach(model.placements.placements) { placement in
                        LayoutButton(placement: placement,
                                     shortcut: model.placements.shortcut(for: placement),
                                     unavailable: model.unavailable.contains(placement.id),
                                     enabled: window.isMovable,
                                     action: { model.onLayout?(placement, window) },
                                     onHover: { inside in
                                         if inside { hoveredPlacement = placement }
                                         else if hoveredPlacement == placement { hoveredPlacement = nil }
                                     })
                        .onDisappear {
                            if hoveredPlacement == placement { hoveredPlacement = nil }
                        }
                    }
                }
                .padding(3)
            }
            .frame(maxHeight: .infinity)
        }
    }

    private func smallAction(_ title: String, _ symbol: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: symbol).font(.system(size: 12, weight: .semibold))
                Text(title).font(.system(size: 9.5, weight: .medium, design: .rounded)).lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(MadoTheme.card.opacity(0.8)))
            .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(MadoTheme.hairline.opacity(0.55), lineWidth: 1))
            .foregroundStyle(MadoTheme.textSecondary)
            .contentShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.4)
    }
}

private extension Text {
    func footerStyle() -> some View {
        self.font(.system(size: 10.5, weight: .medium, design: .rounded))
            .foregroundStyle(MadoTheme.textSecondary)
    }
}

// MARK: - Row

struct WindowRow: View {
    let window: ManagedWindow
    let selected: Bool
    let swapAnchor: WindowIdentity?
    let onSelect: () -> Void
    let onActivate: () -> Void
    @State private var hovering = false

    private var activationTitle: String {
        if swapAnchor == window.identity { return "入れ替えを解除" }
        if swapAnchor != nil { return "入れ替える" }
        return "前面へ"
    }

    var body: some View {
        HStack(spacing: 4) {
            Button(action: onActivate) {
                HStack(spacing: 10) {
                    if let icon = window.icon {
                        Image(nsImage: icon).resizable().interpolation(.high).frame(width: 26, height: 26)
                    } else {
                        Image(systemName: "macwindow")
                            .font(.system(size: 16))
                            .foregroundStyle(MadoTheme.textSecondary)
                            .frame(width: 26, height: 26)
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        Text(window.displayTitle)
                            .font(.system(size: 13.5, weight: selected ? .semibold : .regular, design: .rounded))
                            .foregroundStyle(MadoTheme.textPrimary)
                            .lineLimit(1)
                        Text(window.appName)
                            .font(.system(size: 10.5, weight: .medium, design: .rounded))
                            .foregroundStyle(MadoTheme.textSecondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 2)
                    if window.isMinimized {
                        Image(systemName: "minus.circle")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(MadoTheme.textTertiary)
                            .accessibilityLabel("最小化")
                    }
                    if !window.isMovable {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(MadoTheme.danger)
                            .accessibilityLabel(window.blockingReason ?? "配置できません")
                    }
                    if swapAnchor != nil {
                        rowBadge(swapAnchor == window.identity ? "入れ替え元" : "入れ替える", active: swapAnchor == window.identity)
                    }
                }
                .padding(.leading, 10)
                .padding(.trailing, 6)
                .padding(.vertical, 8)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("\(window.displayTitle) を\(activationTitle)")
            .accessibilityLabel("\(window.displayTitle) を\(activationTitle)")

            if swapAnchor == nil {
                Button(action: onSelect) {
                    rowBadge("配置", active: selected)
                        .padding(.trailing, 8)
                        .padding(.vertical, 8)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("配置する窓として選択")
                .accessibilityLabel("\(window.displayTitle) を配置する窓として選択")
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(selected ? MadoTheme.rowSelected : (hovering ? MadoTheme.rowHover : Color.clear))
        )
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.10), value: selected)
    }

    private func rowBadge(_ title: String, active: Bool) -> some View {
        Text(title)
            .font(.system(size: 10.5, weight: .semibold, design: .rounded))
            .foregroundStyle(active ? MadoTheme.accent : MadoTheme.textSecondary)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(Capsule().fill(active ? MadoTheme.accentSoft : MadoTheme.card))
    }
}

final class SwitcherPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

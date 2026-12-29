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

// MARK: - Model (unchanged public surface)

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

    var onRaise: ((ManagedWindow) -> Void)?
    var onLayout: ((LayoutKind, ManagedWindow) -> Void)?
    var onSwap: ((WindowIdentity, WindowIdentity) -> Void)?
    var onUndo: (() -> Void)?
    var onClose: (() -> Void)?
    var onOpenSettings: ((PrivacyPermission) -> Void)?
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

    func toggleSwapAnchor() {
        guard let w = selectedWindow else { return }
        if let anchor = swapAnchor {
            if anchor == w.identity {
                swapAnchor = nil
                setStatus("入れ替えをキャンセルしました")
            } else if windows.contains(where: { $0.identity == anchor }) {
                let a = anchor
                swapAnchor = nil
                onSwap?(a, w.identity)
            } else {
                swapAnchor = w.identity
                setStatus("入れ替え元に設定しました。もう一方の窓を選んで ⌃⌥X を押してください")
            }
        } else {
            swapAnchor = w.identity
            setStatus("入れ替え元に設定しました。もう一方の窓を選んで ⌃⌥X を押してください")
        }
    }
}

// MARK: - Layout glyphs & buttons

func normalizedGlyphRect(_ kind: LayoutKind) -> CGRect {
    switch kind {
    case .leftHalf: return CGRect(x: 0, y: 0, width: 0.5, height: 1)
    case .rightHalf: return CGRect(x: 0.5, y: 0, width: 0.5, height: 1)
    case .topHalf: return CGRect(x: 0, y: 0.5, width: 1, height: 0.5)
    case .bottomHalf: return CGRect(x: 0, y: 0, width: 1, height: 0.5)
    case .left60: return CGRect(x: 0, y: 0, width: 0.6, height: 1)
    case .right40: return CGRect(x: 0.6, y: 0, width: 0.4, height: 1)
    case .left40: return CGRect(x: 0, y: 0, width: 0.4, height: 1)
    case .right60: return CGRect(x: 0.4, y: 0, width: 0.6, height: 1)
    case .maximize: return CGRect(x: 0, y: 0, width: 1, height: 1)
    case .center: return CGRect(x: 0.22, y: 0.22, width: 0.56, height: 0.56)
    }
}

struct LayoutGlyph: View {
    let kind: LayoutKind
    var highlighted: Bool = false

    var body: some View {
        GeometryReader { geo in
            let inset: CGFloat = 3
            let w = max(1, geo.size.width - inset * 2)
            let h = max(1, geo.size.height - inset * 2)
            let r = normalizedGlyphRect(kind)
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(MadoTheme.card)
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(highlighted ? MadoTheme.accent : MadoTheme.accent.opacity(0.82))
                    .frame(width: max(4, w * r.width), height: max(4, h * r.height))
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
    let kind: LayoutKind
    let enabled: Bool
    let action: () -> Void
    @State private var hovering = false
    var onHover: ((Bool) -> Void)? = nil

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                LayoutGlyph(kind: kind, highlighted: hovering && enabled)
                    .frame(width: 44, height: 30)
                Text(kind.title)
                    .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(MadoTheme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(kind.keyHint)
                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                    .foregroundStyle(MadoTheme.textTertiary)
                    .lineLimit(1)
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
            onHover?(inside)
        }
    }
}

// MARK: - Mini desktop diagram

struct MiniDesktop: View {
    let window: ManagedWindow
    let previewKind: LayoutKind?

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            let rect = windowRect(in: size)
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
                        HStack(spacing: 2.5) {
                            Circle().fill(Color(.sRGB, red: 1.0, green: 0.42, blue: 0.38)).frame(width: 4, height: 4)
                            Circle().fill(Color(.sRGB, red: 1.0, green: 0.76, blue: 0.25)).frame(width: 4, height: 4)
                            Circle().fill(Color(.sRGB, red: 0.30, green: 0.80, blue: 0.38)).frame(width: 4, height: 4)
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 4).padding(.top, 4)
                    }
                    .overlay(alignment: .bottomTrailing) {
                        if let icon = window.icon {
                            Image(nsImage: icon).resizable().frame(width: 16, height: 16)
                                .padding(3)
                        }
                    }
                    .overlay(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .stroke(previewKind != nil ? MadoTheme.accent : Color.white.opacity(0.6), lineWidth: previewKind != nil ? 1.6 : 1)
                    )
                    .shadow(color: Color.black.opacity(0.18), radius: 4, y: 2)
                    .frame(width: max(14, size.width * rect.width - 10), height: max(12, size.height * rect.height - 10))
                    .position(x: rect.midX * size.width, y: (1 - rect.midY) * size.height)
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

    private func windowRect(in size: CGSize) -> CGRect {
        if let kind = previewKind { return normalizedGlyphRect(kind) }
        guard let screen = NSScreen.screens.first(where: { $0.frame.intersects(window.frame) }) else {
            return CGRect(x: 0.2, y: 0.2, width: 0.6, height: 0.6)
        }
        let vf = screen.visibleFrame
        let f = window.frame
        let x = (f.minX - vf.minX) / max(1, vf.width)
        let y = (f.minY - vf.minY) / max(1, vf.height)
        let w = f.width / max(1, vf.width)
        let h = f.height / max(1, vf.height)
        return CGRect(x: min(max(0, x), 1), y: min(max(0, y), 1), width: min(max(0.12, w), 1), height: min(max(0.12, h), 1))
    }
}

// MARK: - Main switcher view

struct SwitcherView: View {
    @ObservedObject var model: SwitcherModel
    @FocusState private var searchFocused: Bool
    @State private var hoveredKind: LayoutKind?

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
            Text("Mado はウィンドウの一覧取得と、選んだ窓の位置・サイズ変更にのみアクセシビリティを使用します。\nタイトルや画像を外部に送信することはありません。画面収録の許可が必要なのはプレビューだけです。")
                .font(.system(size: 13, design: .rounded))
                .foregroundStyle(MadoTheme.textSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 540)
            HStack(spacing: 12) {
                Button {
                    model.onOpenSettings?(.accessibility)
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
                Text("前面へ").footerStyle()
                Spacer(minLength: 0)
                KeyHint(text: "esc")
                Text("中止").footerStyle()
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
                                          isSwapAnchor: model.swapAnchor == window.identity,
                                          onSelect: { model.selectedIndex = index },
                                          onRaise: {
                                              model.selectedIndex = index
                                              model.onRaise?(window)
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

    private func targetFrame(for window: ManagedWindow) -> (frame: CGRect, display: DisplayInfo?) {
        let displays = WindowManager.displays()
        let display = WindowManager.display(containing: window.frame, in: displays)
        let base = window.frame
        guard let kind = hoveredKind, let screen = display else {
            return (base, display)
        }
        let frame = LayoutCalculator.frame(for: kind, visibleFrame: screen.visibleFrame, currentFrame: base)
        return (frame, WindowManager.display(containing: frame, in: displays) ?? screen)
    }

    private var detailPanel: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let w = model.selectedWindow {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 12) {
                        // Header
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
                            if #available(macOS 14.0, *) {
                                WindowPreview(window: w) {
                                    model.onOpenSettings?(.screenRecording)
                                }
                                .id(w.id)
                                .font(.system(size: 11.5, weight: .medium, design: .rounded))
                                .buttonStyle(.plain)
                                .foregroundStyle(MadoTheme.accent)
                            }
                        }

                        // Mini desktop diagram
                        HStack(spacing: 12) {
                            MiniDesktop(window: w, previewKind: hoveredKind)
                                .frame(width: 150, height: 96)
                            VStack(alignment: .leading, spacing: 5) {
                                Text(hoveredKind == nil ? "現在の配置" : "配置先のプレビュー")
                                    .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                                    .foregroundStyle(MadoTheme.textTertiary)
                                Text(hoveredKind?.title ?? "選んだ窓の位置")
                                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                                    .foregroundStyle(MadoTheme.textPrimary)
                                let target = targetFrame(for: w)
                                Text(String(format: "位置 (%d, %d) ・ サイズ %d × %d", Int(target.frame.minX), Int(target.frame.minY), Int(target.frame.width), Int(target.frame.height)))
                                    .font(.system(size: 10, weight: .regular, design: .monospaced))
                                    .foregroundStyle(MadoTheme.textSecondary)
                                    .lineLimit(2)
                                    .fixedSize(horizontal: false, vertical: true)
                                if let name = target.display?.name {
                                    Label(hoveredKind == nil ? "画面: \(name)" : "配置先の画面: \(name)", systemImage: "display")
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

                        // Layout grid
                        VStack(alignment: .leading, spacing: 7) {
                            HStack {
                                Text("配置")
                                    .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                                    .foregroundStyle(MadoTheme.textSecondary)
                                Spacer()
                                Text("10 種類 ・ ホバーで移動先を確認")
                                    .font(.system(size: 10, design: .rounded))
                                    .foregroundStyle(MadoTheme.textTertiary)
                            }
                            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 5), spacing: 6) {
                                ForEach(LayoutKind.allCases, id: \.self) { kind in
                                    LayoutButton(kind: kind, enabled: w.isMovable, action: {
                                        model.onLayout?(kind, w)
                                    }, onHover: { inside in
                                        if inside { hoveredKind = kind }
                                        else if hoveredKind == kind { hoveredKind = nil }
                                    })
                                }
                            }
                        }

                        // Primary actions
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

                        // Secondary actions row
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
                }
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

            Spacer(minLength: 0)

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
    let isSwapAnchor: Bool
    let onSelect: () -> Void
    let onRaise: () -> Void
    @State private var hovering = false

    var body: some View {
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
            if isSwapAnchor {
                Text("入れ替え元")
                    .font(.system(size: 9.5, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 7).padding(.vertical, 3)
                    .background(Capsule().fill(MadoTheme.accent))
            }
            if window.isMinimized {
                Image(systemName: "minus.circle")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(MadoTheme.textTertiary)
                    .help("最小化されています")
            }
            if !window.isMovable {
                Image(systemName: "lock.fill")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(MadoTheme.danger)
                    .help(window.blockingReason ?? "")
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(selected ? MadoTheme.rowSelected : (hovering ? MadoTheme.rowHover : Color.clear))
        )
        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .onHover { hovering = $0 }
        .onTapGesture(count: 2) { onRaise() }
        .onTapGesture { onSelect() }
        .help(window.blockingReason ?? window.title)
        .animation(.easeOut(duration: 0.10), value: selected)
    }
}

final class SwitcherPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}
